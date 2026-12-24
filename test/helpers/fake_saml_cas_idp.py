#!/usr/bin/env python3
"""Atrapa dostawcy SAML 2.0 (IdP) i serwera CAS do prób logowania zewnętrznego (KS-10).

Tylko biblioteka standardowa Pythona i `openssl` z linii poleceń. Klucz i certyfikat powstają
przy starcie w katalogu tymczasowym i znikają przy wyjściu; nic nie trafia do repozytorium.

    python3 test/helpers/fake_saml_cas_idp.py [--host 127.0.0.1] [--also-bind ADRES]
        [--port 0] [--tls] [--tls-port 0] [--auto-login NAZWA] [--max-seconds 600]
    python3 test/helpers/fake_saml_cas_idp.py --self-test

Pierwsza linia wyjścia to JSON z adresami (`http`, `https`, `samlEntryPoint`, `samlMetadata`,
`casLoginUrl`, `casBaseUrl`, `httpExtra`, `httpsExtra`) i certyfikatem PEM dostawcy SAML
(`certPem`: publiczny certyfikat tymczasowego klucza, do ustawienia `SAML_Custom_Default_cert`).
Potem zdarzenia jako linie JSON na stderr (bez biletów i odpowiedzi SAML) i pod `GET /_events`.

`--also-bind` dodaje drugi adres nasłuchu, np. bramę sieci dockera: serwer Rocket.Chat w kontenerze
sprawdza bilet CAS sam, więc 127.0.0.1 gospodarza jest dla niego niewidoczne. `--tls` dodaje port
HTTPS z certyfikatem z podpisem własnym (Rocket.Chat 9.1 sprawdza bilety CAS tylko po https
i tylko z zaufanym certyfikatem, więc nieudany uścisk TLS też jest zdarzeniem).

SAML (HTTP-Redirect do `/saml/sso`, odpowiedź HTTP-POST do adresu ACS z żądania):
* `GET /saml/sso?SAMLRequest&RelayState`: formularz nazwy użytkownika (z `--auto-login` wysyła się
  sam);
* `POST /saml/sso`: strona z formularzem POST `SAMLResponse` + `RelayState` do ACS. Odpowiedź
  i asercja są podpisane (RSA-SHA256, exc-c14n, podpis kopertowy), atrybuty `username`, `email`,
  `cn`, `InResponseTo` = ID żądania;
* `GET /saml/metadata`, `GET /saml/slo`.

CAS (protokół 1.0, 2.0 i 3.0):
* `GET /cas/login?service`: formularz (z `--auto-login` wysyła się sam). Strona zgłasza też
  `GET /cas/probe?opener=0|1`: czy okno ma `window.opener` (Rocket.Chat 9.1 oddaje token CAS
  tylko przez `window.opener.postMessage`);
* `POST /cas/login`: bilet `ST-…` (jednorazowy, ważny 5 minut, związany z `service`) i
  przekierowanie na `service?ticket=…`;
* `GET /cas/validate` (1.0), `/cas/serviceValidate`, `/cas/proxyValidate`, `/cas/p3/serviceValidate`
  (2.0/3.0, atrybuty `email`, `name`).
"""

import argparse
import atexit
import base64
import datetime
import hashlib
import html
import json
import os
import secrets
import shutil
import signal
import socket
import ssl
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
import xml.etree.ElementTree as ET
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

NS_P = 'urn:oasis:names:tc:SAML:2.0:protocol'
NS_A = 'urn:oasis:names:tc:SAML:2.0:assertion'
NS_DS = 'http://www.w3.org/2000/09/xmldsig#'
EXC_C14N = 'http://www.w3.org/2001/10/xml-exc-c14n#'
RSA_SHA256 = 'http://www.w3.org/2001/04/xmldsig-more#rsa-sha256'
SHA256 = 'http://www.w3.org/2001/04/xmlenc#sha256'
ENVELOPED = 'http://www.w3.org/2000/09/xmldsig#enveloped-signature'
TICKET_SECONDS = 300


def text_escape(value):
    """Tekst elementu w postaci kanonicznej (exc-c14n)."""
    return value.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;').replace('\r', '&#xD;')


def attr_escape(value):
    """Wartość atrybutu w postaci kanonicznej (exc-c14n)."""
    return (value.replace('&', '&amp;').replace('<', '&lt;').replace('"', '&quot;')
            .replace('\t', '&#x9;').replace('\n', '&#xA;').replace('\r', '&#xD;'))


def instant(moment):
    return moment.strftime('%Y-%m-%dT%H:%M:%SZ')


class Keys:
    """Tymczasowy klucz RSA i certyfikat z podpisem własnym (SAML i TLS)."""

    def __init__(self, hosts):
        self.dir = tempfile.mkdtemp(prefix='fake-idp-')
        os.chmod(self.dir, 0o700)
        atexit.register(self.remove)
        self.key = os.path.join(self.dir, 'key.pem')
        self.cert = os.path.join(self.dir, 'cert.pem')
        alt = ','.join(f'IP:{h}' if h.replace('.', '').isdigit() else f'DNS:{h}' for h in hosts)
        subprocess.run(
            ['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-sha256', '-days', '1',
             '-keyout', self.key, '-out', self.cert, '-subj', '/CN=fake-idp',
             '-addext', f'subjectAltName={alt}'],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        with open(self.cert) as f:
            self.cert_pem = f.read()
        self.cert_b64 = ''.join(
            line for line in self.cert_pem.splitlines() if line and not line.startswith('-----'))

    def sign(self, data):
        result = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', self.key],
                                input=data, check=True, capture_output=True)
        return base64.b64encode(result.stdout).decode()

    def verify(self, data, signature):
        pub = os.path.join(self.dir, 'pub.pem')
        sig = os.path.join(self.dir, 'sig.bin')
        subprocess.run(['openssl', 'x509', '-in', self.cert, '-pubkey', '-noout', '-out', pub],
                       check=True)
        with open(sig, 'wb') as f:
            f.write(base64.b64decode(signature))
        result = subprocess.run(['openssl', 'dgst', '-sha256', '-verify', pub, '-signature', sig],
                                input=data, capture_output=True)
        return result.returncode == 0

    def remove(self):
        shutil.rmtree(self.dir, ignore_errors=True)


def signature_xml(keys, reference_id, canonical):
    """`ds:Signature` (kopertowy, exc-c14n, RSA-SHA256) dla elementu o postaci kanonicznej
    [canonical] (bez podpisu). Elementy są pisane od razu w postaci kanonicznej."""
    digest = base64.b64encode(hashlib.sha256(canonical.encode()).digest()).decode()
    body = (
        f'<ds:CanonicalizationMethod Algorithm="{EXC_C14N}"></ds:CanonicalizationMethod>'
        f'<ds:SignatureMethod Algorithm="{RSA_SHA256}"></ds:SignatureMethod>'
        f'<ds:Reference URI="#{reference_id}"><ds:Transforms>'
        f'<ds:Transform Algorithm="{ENVELOPED}"></ds:Transform>'
        f'<ds:Transform Algorithm="{EXC_C14N}"></ds:Transform></ds:Transforms>'
        f'<ds:DigestMethod Algorithm="{SHA256}"></ds:DigestMethod>'
        f'<ds:DigestValue>{digest}</ds:DigestValue></ds:Reference>')
    # Postać kanoniczna SignedInfo poza dokumentem ma własną deklarację `ds`.
    value = keys.sign(f'<ds:SignedInfo xmlns:ds="{NS_DS}">{body}</ds:SignedInfo>'.encode())
    return (
        f'<ds:Signature xmlns:ds="{NS_DS}"><ds:SignedInfo>{body}</ds:SignedInfo>'
        f'<ds:SignatureValue>{value}</ds:SignatureValue><ds:KeyInfo><ds:X509Data>'
        f'<ds:X509Certificate>{keys.cert_b64}</ds:X509Certificate></ds:X509Data></ds:KeyInfo>'
        '</ds:Signature>')


def saml_response(keys, issuer, request_id, acs, audience, username):
    """Podpisana odpowiedź SAML (podpis odpowiedzi i asercji)."""
    now = datetime.datetime.now(datetime.timezone.utc)
    issued = instant(now)
    not_before = instant(now - datetime.timedelta(minutes=1))
    expires = instant(now + datetime.timedelta(minutes=5))
    assertion_id = '_a' + secrets.token_hex(16)
    response_id = '_r' + secrets.token_hex(16)
    email = f'{username}@example.com'
    attributes = ''.join(
        f'<saml:Attribute Name="{attr_escape(name)}" '
        'NameFormat="urn:oasis:names:tc:SAML:2.0:attrname-format:basic">'
        f'<saml:AttributeValue>{text_escape(value)}</saml:AttributeValue></saml:Attribute>'
        for name, value in (('username', username), ('email', email), ('cn', f'Test {username}')))
    in_response = f' InResponseTo="{attr_escape(request_id)}"' if request_id else ''
    head = (f'<saml:Assertion xmlns:saml="{NS_A}" ID="{assertion_id}" IssueInstant="{issued}" '
            f'Version="2.0"><saml:Issuer>{text_escape(issuer)}</saml:Issuer>')
    tail = (
        '<saml:Subject><saml:NameID Format="urn:oasis:names:tc:SAML:1.1:nameid-format:emailAddress">'
        f'{text_escape(email)}</saml:NameID>'
        '<saml:SubjectConfirmation Method="urn:oasis:names:tc:SAML:2.0:cm:bearer">'
        f'<saml:SubjectConfirmationData{in_response} NotOnOrAfter="{expires}" '
        f'Recipient="{attr_escape(acs)}"></saml:SubjectConfirmationData>'
        '</saml:SubjectConfirmation></saml:Subject>'
        f'<saml:Conditions NotBefore="{not_before}" NotOnOrAfter="{expires}">'
        f'<saml:AudienceRestriction><saml:Audience>{text_escape(audience)}</saml:Audience>'
        '</saml:AudienceRestriction></saml:Conditions>'
        f'<saml:AuthnStatement AuthnInstant="{issued}" SessionIndex="_s{secrets.token_hex(8)}">'
        '<saml:AuthnContext><saml:AuthnContextClassRef>'
        'urn:oasis:names:tc:SAML:2.0:ac:classes:PasswordProtectedTransport'
        '</saml:AuthnContextClassRef></saml:AuthnContext></saml:AuthnStatement>'
        f'<saml:AttributeStatement>{attributes}</saml:AttributeStatement></saml:Assertion>')
    assertion = head + signature_xml(keys, assertion_id, head + tail) + tail
    # `saml` zadeklarowane osobno w Issuer i w asercji: obie części są wtedy od razu w postaci
    # kanonicznej także jako fragmenty całej odpowiedzi.
    head = (f'<samlp:Response xmlns:samlp="{NS_P}" Destination="{attr_escape(acs)}" '
            f'ID="{response_id}"{in_response} IssueInstant="{issued}" Version="2.0">'
            f'<saml:Issuer xmlns:saml="{NS_A}">{text_escape(issuer)}</saml:Issuer>')
    tail = ('<samlp:Status><samlp:StatusCode Value="urn:oasis:names:tc:SAML:2.0:status:Success">'
            f'</samlp:StatusCode></samlp:Status>{assertion}</samlp:Response>')
    return head + signature_xml(keys, response_id, head + tail) + tail


def parse_authn_request(encoded):
    """Żądanie HTTP-Redirect: base64 z DEFLATE bez nagłówka."""
    raw = base64.b64decode(encoded)
    try:
        xml = zlib.decompress(raw, -15)
    except zlib.error:
        xml = raw
    root = ET.fromstring(xml)
    issuer = root.find(f'{{{NS_A}}}Issuer')
    return {
        'id': root.get('ID', ''),
        'acs': root.get('AssertionConsumerServiceURL', ''),
        'issuer': issuer.text.strip() if issuer is not None and issuer.text else '',
    }


class State:
    def __init__(self, args, keys):
        self.args = args
        self.keys = keys
        self.lock = threading.Lock()
        self.events = []
        self.tickets = {}
        self.issuer = ''

    def event(self, kind, **data):
        entry = {'t': round(time.time(), 3), 'event': kind, **data}
        with self.lock:
            self.events.append(entry)
        print(json.dumps(entry, ensure_ascii=False), file=sys.stderr, flush=True)

    def issue_ticket(self, service, username):
        ticket = 'ST-' + secrets.token_urlsafe(24)
        with self.lock:
            self.tickets[ticket] = (service, username, time.time() + TICKET_SECONDS)
        return ticket

    def redeem(self, ticket, service):
        with self.lock:
            entry = self.tickets.pop(ticket, None)
        if entry is None:
            return None, 'INVALID_TICKET'
        expected, username, deadline = entry
        if time.time() > deadline:
            return None, 'INVALID_TICKET'
        if service != expected:
            return None, 'INVALID_SERVICE'
        return username, None


def page(title, body, script=''):
    return (f'<!doctype html><html><head><meta charset="utf-8"><title>{html.escape(title)}</title>'
            '<style>body{font:16px sans-serif;margin:40px}input,button{font-size:16px}</style>'
            f'</head><body><h1>{html.escape(title)}</h1>{body}{script}</body></html>')


def make_handler(state):
    args = state.args

    class Handler(BaseHTTPRequestHandler):
        server_version = 'fake-saml-cas-idp'

        def log_message(self, *_):
            pass

        def _send(self, status, body, content_type='text/html; charset=utf-8', headers=()):
            data = body.encode()
            self.send_response(status)
            self.send_header('Content-Type', content_type)
            self.send_header('Content-Length', str(len(data)))
            self.send_header('Cache-Control', 'no-store')
            for name, value in headers:
                self.send_header(name, value)
            self.end_headers()
            self.wfile.write(data)

        def _redirect(self, location):
            self.send_response(302)
            self.send_header('Location', location)
            self.send_header('Content-Length', '0')
            self.end_headers()

        def _form(self):
            length = int(self.headers.get('Content-Length') or 0)
            raw = self.rfile.read(length).decode()
            return {k: v[0] for k, v in urllib.parse.parse_qs(raw, keep_blank_values=True).items()}

        def _base(self):
            scheme = 'https' if isinstance(self.connection, ssl.SSLSocket) else 'http'
            return f'{scheme}://{self.headers.get("Host") or args.host}'

        def do_GET(self):
            url = urllib.parse.urlsplit(self.path)
            query = {k: v[0] for k, v in urllib.parse.parse_qs(url.query).items()}
            route = {
                '/_events': self._events,
                '/saml/sso': self._saml_sso,
                '/saml/metadata': self._saml_metadata,
                '/saml/slo': self._saml_slo,
                '/cas/login': self._cas_login,
                '/cas/probe': self._cas_probe,
                '/cas/logout': self._cas_logout,
                '/cas/validate': self._cas_validate1,
                '/cas/serviceValidate': self._cas_validate2,
                '/cas/proxyValidate': self._cas_validate2,
                '/cas/p3/serviceValidate': self._cas_validate2,
            }.get(url.path)
            if route is None:
                self._send(404, 'nie ma', 'text/plain; charset=utf-8')
                return
            route(query)

        def do_POST(self):
            url = urllib.parse.urlsplit(self.path)
            if url.path == '/saml/sso':
                self._saml_login(self._form())
            elif url.path == '/cas/login':
                self._cas_submit(self._form())
            else:
                self._send(404, 'nie ma', 'text/plain; charset=utf-8')

        def _events(self, _):
            with state.lock:
                events = list(state.events)
            self._send(200, json.dumps(events), 'application/json')

        # SAML

        def _saml_sso(self, query):
            encoded = query.get('SAMLRequest')
            if not encoded:
                self._send(400, page('SAML', '<p>Brak SAMLRequest.</p>'))
                return
            try:
                request = parse_authn_request(encoded)
            except (ValueError, ET.ParseError, zlib.error):
                state.event('saml-request-invalid')
                self._send(400, page('SAML', '<p>Nieczytelne SAMLRequest.</p>'))
                return
            relay = query.get('RelayState', '')
            state.event('saml-authn-request', requestId=request['id'], acs=request['acs'],
                        spIssuer=request['issuer'], relayState=relay,
                        signed='Signature' in query)
            fields = ''.join(
                f'<input type="hidden" name="{n}" value="{html.escape(v)}">'
                for n, v in (('SAMLRequest', encoded), ('RelayState', relay)))
            body = (f'<form method="post" action="/saml/sso">{fields}'
                    '<label>Użytkownik <input name="username" autofocus></label> '
                    '<button type="submit">Zaloguj</button></form>')
            self._send(200, page('Atrapa IdP SAML', body, self._autosubmit()))

        def _saml_login(self, form):
            username = form.get('username', '').strip()
            try:
                request = parse_authn_request(form.get('SAMLRequest', ''))
            except (ValueError, ET.ParseError, zlib.error):
                self._send(400, page('SAML', '<p>Nieczytelne SAMLRequest.</p>'))
                return
            acs = request['acs'] or args.acs
            if not username or not acs:
                self._send(400, page('SAML', '<p>Brak użytkownika albo adresu ACS.</p>'))
                return
            issuer = args.saml_issuer or f'{self._base()}/saml/metadata'
            response = saml_response(state.keys, issuer, request['id'], acs,
                                     request['issuer'], username)
            state.event('saml-response', username=username, acs=acs, requestId=request['id'])
            fields = ''.join(
                f'<input type="hidden" name="{n}" value="{html.escape(v)}">'
                for n, v in (('SAMLResponse', base64.b64encode(response.encode()).decode()),
                             ('RelayState', form.get('RelayState', ''))))
            body = (f'<form method="post" action="{html.escape(acs)}">{fields}'
                    '<button type="submit">Dalej</button></form>')
            self._send(200, page('Atrapa IdP SAML', body,
                                 '<script>document.forms[0].submit()</script>'))

        def _saml_metadata(self, _):
            base = self._base()
            entity = args.saml_issuer or f'{base}/saml/metadata'
            xml = (
                f'<md:EntityDescriptor xmlns:md="urn:oasis:names:tc:SAML:2.0:metadata" '
                f'entityID="{attr_escape(entity)}"><md:IDPSSODescriptor '
                f'protocolSupportEnumeration="{NS_P}"><md:KeyDescriptor use="signing">'
                f'<ds:KeyInfo xmlns:ds="{NS_DS}"><ds:X509Data><ds:X509Certificate>'
                f'{state.keys.cert_b64}</ds:X509Certificate></ds:X509Data></ds:KeyInfo>'
                '</md:KeyDescriptor><md:SingleSignOnService '
                'Binding="urn:oasis:names:tc:SAML:2.0:bindings:HTTP-Redirect" '
                f'Location="{base}/saml/sso"></md:SingleSignOnService></md:IDPSSODescriptor>'
                '</md:EntityDescriptor>')
            self._send(200, xml, 'application/samlmetadata+xml')

        def _saml_slo(self, _):
            state.event('saml-logout')
            self._send(200, page('SAML', '<p>Wylogowano.</p>'))

        # CAS

        def _autosubmit(self):
            if not args.auto_login:
                return ''
            name = json.dumps(args.auto_login)
            return ('<script>var f=document.forms[0];f.username.value=' + name +
                    ';setTimeout(function(){f.submit()},300)</script>')

        def _cas_login(self, query):
            service = query.get('service', '')
            state.event('cas-login-page', service=service)
            if not service:
                self._send(400, page('CAS', '<p>Brak parametru service.</p>'))
                return
            body = ('<form method="post" action="/cas/login">'
                    f'<input type="hidden" name="service" value="{html.escape(service)}">'
                    '<label>Użytkownik <input name="username" autofocus></label> '
                    '<button type="submit">Zaloguj</button></form>')
            # Czy okno ma window.opener: Rocket.Chat 9.1 oddaje token tylko przez postMessage.
            probe = ('<script>new Image().src="/cas/probe?opener="+(window.opener?1:0)'
                     '+"&t="+Date.now()</script>')
            self._send(200, page('Atrapa CAS', body, probe + self._autosubmit()))

        def _cas_probe(self, query):
            state.event('cas-window', opener=query.get('opener') == '1')
            self._send(200, '', 'text/plain')

        def _cas_submit(self, form):
            service = form.get('service', '')
            username = form.get('username', '').strip()
            if not service or not username:
                self._send(400, page('CAS', '<p>Brak użytkownika albo parametru service.</p>'))
                return
            ticket = state.issue_ticket(service, username)
            state.event('cas-ticket', username=username, service=service)
            separator = '&' if '?' in service else '?'
            self._redirect(f'{service}{separator}ticket={urllib.parse.quote(ticket)}')

        def _cas_logout(self, _):
            self._send(200, page('CAS', '<p>Wylogowano.</p>'))

        def _cas_validate1(self, query):
            username, error = state.redeem(query.get('ticket', ''), query.get('service', ''))
            state.event('cas-validate', version='1.0', ok=username is not None, error=error,
                        service=query.get('service', ''))
            self._send(200, f'yes\n{username}\n' if username else 'no\n\n', 'text/plain')

        def _cas_validate2(self, query):
            username, error = state.redeem(query.get('ticket', ''), query.get('service', ''))
            state.event('cas-validate', version='2.0', ok=username is not None, error=error,
                        service=query.get('service', ''))
            if username:
                inner = (f'<cas:authenticationSuccess><cas:user>{text_escape(username)}</cas:user>'
                         f'<cas:attributes><cas:email>{text_escape(username)}@example.com'
                         f'</cas:email><cas:name>Test {text_escape(username)}</cas:name>'
                         '</cas:attributes></cas:authenticationSuccess>')
            else:
                inner = (f'<cas:authenticationFailure code="{error}">bilet odrzucony'
                         '</cas:authenticationFailure>')
            self._send(200, "<cas:serviceResponse xmlns:cas='http://www.yale.edu/tp/cas'>"
                       f'{inner}</cas:serviceResponse>', 'application/xml')

    return Handler


class TlsServer(ThreadingHTTPServer):
    """HTTPS z uściskiem w wątku żądania: nieudany uścisk (np. klient nie ufa certyfikatowi)
    jest zdarzeniem, a nie zatrzymaniem serwera."""

    def __init__(self, address, handler, context, state):
        super().__init__(address, handler)
        self.context = context
        self.state = state

    def finish_request(self, request, client_address):
        try:
            tls = self.context.wrap_socket(request, server_side=True)
        except (ssl.SSLError, OSError) as error:
            self.state.event('tls-handshake-failed', client=client_address[0],
                             reason=getattr(error, 'reason', None) or type(error).__name__)
            return
        self.state.event('tls-connection', client=client_address[0])
        self.RequestHandlerClass(tls, client_address, self)


def serve(args):
    hosts = [args.host, *args.also_bind]
    keys = Keys(hosts)
    state = State(args, keys)
    handler = make_handler(state)
    servers = []
    http_port = args.port
    for host in hosts:
        server = ThreadingHTTPServer((host, http_port), handler)
        http_port = server.server_address[1]
        servers.append(server)
    https_port = None
    if args.tls:
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(keys.cert, keys.key)
        https_port = args.tls_port
        for host in hosts:
            server = TlsServer((host, https_port), handler, context, state)
            https_port = server.server_address[1]
            servers.append(server)
    for server in servers:
        server.daemon_threads = True
        threading.Thread(target=server.serve_forever, daemon=True).start()

    http = f'http://{args.host}:{http_port}'
    https = f'https://{args.host}:{https_port}' if https_port else None
    print(json.dumps({
        'http': http,
        'https': https,
        'httpExtra': [f'http://{h}:{http_port}' for h in args.also_bind],
        'httpsExtra': [f'https://{h}:{https_port}' for h in args.also_bind] if https_port else [],
        'samlEntryPoint': f'{http}/saml/sso',
        'samlMetadata': f'{http}/saml/metadata',
        'casLoginUrl': f'{http}/cas/login',
        'casBaseUrl': f'{https or http}/cas',
        'certPem': keys.cert_pem,
    }), flush=True)

    done = threading.Event()
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: done.set())
    done.wait(args.max_seconds)
    for server in servers:
        server.shutdown()
        server.server_close()
    keys.remove()


def self_test():
    """Podpis odpowiedzi sprawdzony niezależnie: postać kanoniczna fragmentów (C14N 2.0 z biblioteki
    standardowej daje dla tych dokumentów to samo co exc-c14n), skróty i podpisy (`openssl`)."""
    keys = Keys(['127.0.0.1'])
    try:
        response = saml_response(keys, 'http://idp.example/meta', '_req1',
                                 'http://sp.example/_saml/validate/p', 'http://sp.example/meta',
                                 'jan&<"x>')
        assert ET.canonicalize(response) == response, 'odpowiedź nie jest kanoniczna'
        root = ET.fromstring(response)
        assertion = root.find(f'{{{NS_A}}}Assertion')
        assert assertion is not None
        checked = 0
        for element, owner in ((root, response), (assertion, None)):
            signature = element.find(f'{{{NS_DS}}}Signature')
            assert signature is not None, 'brak podpisu'
            start = owner.index('<ds:Signature') if owner else None
            if owner is None:
                a_start = response.index('<saml:Assertion')
                a_end = response.index('</saml:Assertion>') + len('</saml:Assertion>')
                owner = response[a_start:a_end]
                start = owner.index('<ds:Signature')
            end = owner.index('</ds:Signature>', start) + len('</ds:Signature>')
            # Pierwszy podpis w napisie należy do tego elementu (podpis asercji jest po jej Issuer,
            # podpis odpowiedzi przed asercją).
            unsigned = owner[:start] + owner[end:]
            assert ET.canonicalize(unsigned) == unsigned
            digest = base64.b64encode(hashlib.sha256(unsigned.encode()).digest()).decode()
            assert signature.find(f'.//{{{NS_DS}}}DigestValue').text == digest, 'zły skrót'
            info = owner[owner.index('<ds:SignedInfo', start):owner.index('</ds:SignedInfo>', start)
                         + len('</ds:SignedInfo>')]
            info = info.replace('<ds:SignedInfo>', f'<ds:SignedInfo xmlns:ds="{NS_DS}">', 1)
            assert ET.canonicalize(info) == info
            value = signature.find(f'{{{NS_DS}}}SignatureValue').text
            assert keys.verify(info.encode(), value), 'zły podpis'
            checked += 1
        assert root.get('InResponseTo') == '_req1'
        names = [a.get('Name') for a in assertion.iter(f'{{{NS_A}}}Attribute')]
        assert names == ['username', 'email', 'cn'], names
        request = ('<samlp:AuthnRequest xmlns:samlp="urn:oasis:names:tc:SAML:2.0:protocol" '
                   'xmlns:saml="urn:oasis:names:tc:SAML:2.0:assertion" ID="_x" '
                   'AssertionConsumerServiceURL="http://sp/acs"><saml:Issuer>sp</saml:Issuer>'
                   '</samlp:AuthnRequest>')
        packed = zlib.compressobj(9, zlib.DEFLATED, -15)
        encoded = base64.b64encode(packed.compress(request.encode()) + packed.flush()).decode()
        assert parse_authn_request(encoded) == {'id': '_x', 'acs': 'http://sp/acs', 'issuer': 'sp'}
        print(f'OK   {checked} podpisy SAML, żądanie HTTP-Redirect')
    finally:
        keys.remove()


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('--host', default='127.0.0.1')
    parser.add_argument('--also-bind', action='append', default=[], metavar='ADRES')
    parser.add_argument('--port', type=int, default=0)
    parser.add_argument('--tls', action='store_true')
    parser.add_argument('--tls-port', type=int, default=0)
    parser.add_argument('--auto-login', metavar='NAZWA')
    parser.add_argument('--acs', default='', help='ACS, gdy żądanie SAML go nie podaje')
    parser.add_argument('--saml-issuer', default='')
    parser.add_argument('--max-seconds', type=float, default=600)
    parser.add_argument('--self-test', action='store_true')
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    for host in [args.host, *args.also_bind]:
        socket.inet_aton(host)  # tylko adresy IPv4, żadnych nazw ani 0.0.0.0
        if host == '0.0.0.0':
            parser.error('0.0.0.0 niedozwolone')
    serve(args)


if __name__ == '__main__':
    main()
