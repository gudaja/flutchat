#!/usr/bin/env python3
"""Emulator aplikacji Rocket.Chat (Apps-Engine) jako proxy przed serwerem.

Serwer bez licencji instaluje prywatną aplikację, ale nie pozwala jej włączyć
(`license-prevented`). Ten proxy udaje włączoną aplikację „Flutchat Test” dla klientów,
które łączą się przez niego (flutchat i oryginalny klient web), a resztę przekazuje
do prawdziwego serwera bez zmian:

- `POST /api/apps/ui.interaction/<APP_ID>`: scenariusze aplikacji (okna, panel, baner,
  błędy, wolna odpowiedź, brak odpowiedzi, błąd 500), jak w aplikacji TypeScript;
- `GET /api/apps/actionButtons`, `GET /api/apps/languages`: przyciski akcji;
- `GET /api/v1/commands.list` (dopisuje `/f14`) i `POST /api/v1/commands.run` dla `/f14`;
- `video-conference.*`: dostawca rozmów `f14` (rozmowa i wiadomość zapisywane w bazie
  przez mongosh, żeby serwer sam rozgłaszał zmiany wiadomości);
- `/f14-call/<id>`: prosta strona „zamiast rozmowy”.

Zdarzenia, które prawdziwy serwer wysyła przez DDP (`<uid>/uiInteraction`, `<uid>/message`),
proxy wstrzykuje w strumień WebSocket (zwykły DDP i SockJS). Każde żądanie do aplikacji trafia
do dziennika JSONL (bez nagłówków, więc bez tokenów), z rozróżnieniem klienta po User-Agent.

Użycie: emulator.py [--port 3299] [--upstream 127.0.0.1:3200] [--log plik.jsonl]
"""
import argparse
import http.client
import json
import os
import random
import socket
import string
import struct
import subprocess
import threading
import time
import urllib.parse
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

APP_ID = 'fa91d12f-cc03-4e68-b491-df233a4294da'
HOP = {'connection', 'keep-alive', 'proxy-authenticate', 'proxy-authorization', 'te',
       'trailers', 'transfer-encoding', 'upgrade', 'content-length', 'accept-encoding'}

ARGS = None
LOG_LOCK = threading.Lock()
SOCKETS_LOCK = threading.Lock()
SOCKETS = []  # aktywne połączenia WebSocket: WsBridge
SCENARIO = {'delay': 0}  # stan przełączany przez POST /f14-control


def rid(n=17):
    return ''.join(random.choice(string.ascii_letters + string.digits) for _ in range(n))


def now_iso():
    return datetime.now(timezone.utc).isoformat(timespec='milliseconds').replace('+00:00', 'Z')


def log(entry):
    entry = {'t': now_iso(), **entry}
    with LOG_LOCK:
        with open(ARGS.log, 'a', encoding='utf-8') as f:
            f.write(json.dumps(entry, ensure_ascii=False) + '\n')


# --- UiKit: bloki i widoki ------------------------------------------------------------

def pt(text):
    return {'type': 'plain_text', 'text': text, 'emoji': True}


def md(text):
    return {'type': 'mrkdwn', 'text': text}


def opts(*labels):
    return [{'text': pt(l), 'value': l.lower().replace(' ', '-')} for l in labels]


def el(kind, action_id, block_id, **extra):
    return {'type': kind, 'actionId': action_id, 'appId': APP_ID, 'blockId': block_id, **extra}


def button(text, action_id, block_id, **extra):
    return el('button', action_id, block_id, text=pt(text), **extra)


IMG = 'http://127.0.0.1:3200/images/logo/android-chrome-512x512.png'


def message_blocks(tag='bloki'):
    """Wszystkie bloki i elementy ui-kit, które mają sens w wiadomości."""
    b = []
    b.append({'type': 'section', 'blockId': 's-text', 'appId': APP_ID,
              'text': md(f'*{tag}*: sekcja z _mrkdwn_, ~skreśleniem~ i `kodem`, <https://rocket.chat|link>')})
    b.append({'type': 'section', 'blockId': 's-fields', 'appId': APP_ID,
              'text': pt('Sekcja z polami (plain_text)'),
              'fields': [md('*Pole 1*\nwartość'), pt('Pole 2'), md('*Pole 3*'), pt('Pole 4 bardzo długie ' * 3)]})
    b.append({'type': 'section', 'blockId': 's-acc-btn', 'appId': APP_ID, 'text': md('Akcesorium: przycisk'),
              'accessory': button('Otwórz okno', 'open_modal', 's-acc-btn', value='z-sekcji')})
    b.append({'type': 'section', 'blockId': 's-acc-img', 'appId': APP_ID, 'text': md('Akcesorium: obraz'),
              'accessory': {'type': 'image', 'imageUrl': IMG, 'altText': 'logo'}})
    b.append({'type': 'section', 'blockId': 's-acc-over', 'appId': APP_ID, 'text': md('Akcesorium: overflow'),
              'accessory': el('overflow', 'pick', 's-acc-over', options=opts('Jeden', 'Dwa', 'Trzy'))})
    b.append({'type': 'section', 'blockId': 's-acc-date', 'appId': APP_ID, 'text': md('Akcesorium: datepicker'),
              'accessory': el('datepicker', 'pick', 's-acc-date', initialDate='2026-12-24',
                              placeholder=pt('Data'))})
    b.append({'type': 'section', 'blockId': 's-acc-sel', 'appId': APP_ID, 'text': md('Akcesorium: static_select'),
              'accessory': el('static_select', 'pick', 's-acc-sel', options=opts('Czerwony', 'Zielony'),
                              placeholder=pt('Kolor'))})
    b.append({'type': 'divider', 'blockId': 'div1', 'appId': APP_ID})
    b.append({'type': 'image', 'blockId': 'img1', 'appId': APP_ID, 'imageUrl': IMG, 'altText': 'logo duże',
              'title': pt('Blok obrazu z tytułem')})
    b.append({'type': 'context', 'blockId': 'ctx1', 'appId': APP_ID,
              'elements': [{'type': 'image', 'imageUrl': IMG, 'altText': 'ikonka'}, md('*kontekst* mrkdwn'),
                           pt('kontekst plain')]})
    b.append({'type': 'actions', 'blockId': 'act1', 'appId': APP_ID, 'elements': [
        button('Zwykły', 'noop', 'act1', value='v-zwykly'),
        button('Główny', 'open_modal', 'act1', style='primary', value='v-glowny'),
        button('Niebezpieczny', 'fail', 'act1', style='danger', value='v-danger',
               confirm={'title': pt('Na pewno?'), 'text': pt('Aplikacja zwróci błąd.'),
                        'confirm': pt('Tak'), 'deny': pt('Nie')}),
        button('Link https', 'link', 'act1', url='https://rocket.chat/', value='v-link'),
        button('Wolno 4 s', 'slow', 'act1'),
        button('Bardzo wolno 8 s', 'very_slow', 'act1'),
        button('Bez odpowiedzi', 'nothing', 'act1'),
        button('errorResponse', 'error_response', 'act1'),
        button('Panel', 'bar_open', 'act1'),
        button('Baner', 'banner_open', 'act1'),
    ]})
    b.append({'type': 'actions', 'blockId': 'act2', 'appId': APP_ID, 'elements': [
        el('static_select', 'pick', 'act2', options=opts('A', 'B', 'C'), placeholder=pt('Wybierz')),
        el('multi_static_select', 'pick', 'act2', options=opts('X', 'Y', 'Z'), placeholder=pt('Wiele'),
           initialValue=['x']),
        el('overflow', 'pick', 'act2', options=opts('Pierwsza', 'Druga')),
        el('datepicker', 'pick', 'act2', placeholder=pt('Kiedy?')),
        el('time_picker', 'pick', 'act2', placeholder=pt('Godzina')),
        el('linear_scale', 'pick', 'act2', minValue=1, maxValue=5),
        el('toggle_switch', 'pick', 'act2', options=opts('Przełącznik')),
        el('checkbox', 'pick', 'act2', options=opts('Pole 1', 'Pole 2')),
        el('radio_button', 'pick', 'act2', options=opts('Radio 1', 'Radio 2')),
    ]})
    b.append({'type': 'preview', 'blockId': 'prev1', 'appId': APP_ID,
              'title': [pt('Podgląd linku')], 'description': [pt('Opis podglądu')],
              'thumb': {'url': IMG}, 'externalUrl': 'https://rocket.chat/',
              'footer': {'type': 'context', 'elements': [pt('stopka podglądu')]}})
    b.append({'type': 'callout', 'blockId': 'call1', 'appId': APP_ID, 'title': pt('Callout'),
              'text': pt('Blok callout (ui-kit 9.x)'), 'variant': 'warning'})
    b.append({'type': 'conditional', 'blockId': 'cond1', 'appId': APP_ID, 'when': {'engine': ['rocket.chat']},
              'render': [{'type': 'section', 'text': pt('Blok warunkowy dla rocket.chat')}]})
    return b


# Web 9.1.2 wysypuje się („Application Error”) na checkbox/toggle_switch bez initialOptions
# (`value.includes` na undefined). Domyślnie wysyłamy pustą listę; `noinit` w /f14-control to wyłącza.
NOINIT = {'initialOptions': []}


def form_view(title='Formularz f14', vid='f14-form', note=None):
    blocks = []
    if note:
        blocks.append({'type': 'section', 'blockId': 'note', 'appId': APP_ID, 'text': md(note)})
    blocks += [
        {'type': 'input', 'blockId': 'name', 'appId': APP_ID, 'label': pt('Imię (wymagane)'),
         'element': el('plain_text_input', 'name', 'name', placeholder=pt('np. Ala'))},
        {'type': 'input', 'blockId': 'bio', 'appId': APP_ID, 'label': pt('Opis'), 'optional': True,
         'hint': pt('Kilka zdań'), 'element': el('plain_text_input', 'bio', 'bio', multiline=True)},
        {'type': 'input', 'blockId': 'color', 'appId': APP_ID, 'label': pt('Kolor'),
         'element': el('static_select', 'color', 'color', options=opts('Czerwony', 'Zielony', 'Niebieski'),
                       placeholder=pt('Wybierz kolor'))},
        {'type': 'input', 'blockId': 'tags', 'appId': APP_ID, 'label': pt('Tagi'), 'optional': True,
         'element': el('multi_static_select', 'tags', 'tags', options=opts('Praca', 'Dom', 'Pilne'))},
        {'type': 'input', 'blockId': 'date', 'appId': APP_ID, 'label': pt('Data'), 'optional': True,
         'element': el('datepicker', 'date', 'date')},
        {'type': 'input', 'blockId': 'num', 'appId': APP_ID, 'label': pt('Liczba'), 'optional': True,
         'element': el('number_input', 'num', 'num')},
        {'type': 'input', 'blockId': 'mail', 'appId': APP_ID, 'label': pt('E-mail'), 'optional': True,
         'element': el('email_text_input', 'mail', 'mail')},
        {'type': 'input', 'blockId': 'agree', 'appId': APP_ID, 'label': pt('Zgody'), 'optional': True,
         'element': el('checkbox', 'agree', 'agree', options=opts('Regulamin', 'Newsletter'), **NOINIT)},
        {'type': 'input', 'blockId': 'size', 'appId': APP_ID, 'label': pt('Rozmiar'), 'optional': True,
         'element': el('radio_button', 'size', 'size', options=opts('S', 'M', 'L'))},
        {'type': 'input', 'blockId': 'on', 'appId': APP_ID, 'label': pt('Włączone'), 'optional': True,
         'element': el('toggle_switch', 'on', 'on', options=opts('Tak'), **NOINIT)},
        {'type': 'input', 'blockId': 'scale', 'appId': APP_ID, 'label': pt('Ocena'), 'optional': True,
         'element': el('linear_scale', 'scale', 'scale', minValue=1, maxValue=5)},
        {'type': 'actions', 'blockId': 'mact', 'appId': APP_ID, 'elements': [
            button('Aktualizuj', 'update', 'mact'),
            button('Drugie okno', 'push', 'mact'),
            button('Zamknij', 'close', 'mact'),
            button('Zamknij wszystkie', 'clear', 'mact'),
            button('Wolno 4 s', 'slow_update', 'mact'),
            button('Błąd', 'fail', 'mact', style='danger'),
        ]},
    ]
    return {'appId': APP_ID, 'id': vid, 'type': 'modal', 'title': pt(title), 'showIcon': True,
            'submit': button('Wyślij', 'submit', 'submit', style='primary'),
            'close': button('Anuluj', 'cancel', 'cancel'),
            'blocks': blocks, 'hash': rid(8)}


def second_view():
    return {'appId': APP_ID, 'id': 'f14-second', 'type': 'modal', 'title': pt('Drugie okno'), 'showIcon': True,
            'submit': button('OK', 'submit2', 'submit2', style='primary'),
            'close': button('Wróć', 'cancel2', 'cancel2'),
            'blocks': [{'type': 'section', 'blockId': 's2', 'appId': APP_ID,
                        'text': md('Okno położone na pierwszym (modal.push).')},
                       {'type': 'input', 'blockId': 'second', 'appId': APP_ID, 'label': pt('Pole drugie'),
                        'element': el('plain_text_input', 'second', 'second')},
                       {'type': 'actions', 'blockId': 'mact2', 'appId': APP_ID,
                        'elements': [button('Zamknij to', 'close', 'mact2'),
                                     button('Zamknij wszystkie', 'clear', 'mact2')]}],
            'hash': rid(8)}


def bar_view(n=1):
    return {'appId': APP_ID, 'id': 'f14-bar', 'type': 'contextualBar', 'title': pt(f'Panel f14 ({n})'),
            'showIcon': True,
            'submit': button('Zapisz', 'bar_submit', 'bar_submit', style='primary'),
            'close': button('Zamknij', 'bar_cancel', 'bar_cancel'),
            'blocks': [{'type': 'section', 'blockId': 'bs', 'appId': APP_ID,
                        'text': md(f'Panel boczny aplikacji, wersja *{n}*.')},
                       {'type': 'input', 'blockId': 'barin', 'appId': APP_ID, 'label': pt('Notatka'),
                        'element': el('plain_text_input', 'barin', 'barin')},
                       {'type': 'actions', 'blockId': 'bact', 'appId': APP_ID, 'elements': [
                           button('Aktualizuj panel', 'bar_update', 'bact'),
                           button('Zamknij panel', 'bar_close', 'bact'),
                           button('Okno z panelu', 'open_modal', 'bact')]}],
            'hash': rid(8)}


def banner_fields():
    return {'viewId': 'f14-banner', 'appId': APP_ID, 'inline': False, 'variant': 'warning',
            'icon': 'info', 'title': pt('Baner aplikacji f14'),
            'blocks': [{'type': 'section', 'blockId': 'bn', 'appId': APP_ID,
                        'text': md('Treść baneru z *mrkdwn*.')},
                       {'type': 'actions', 'blockId': 'bnact', 'appId': APP_ID,
                        'elements': [button('Zamknij baner', 'banner_close', 'bnact'),
                                     button('Okno', 'open_modal', 'bnact')]}]}


def interaction(kind, trigger, **rest):
    # Apps-Engine (UIKitInteractionResponder) dokłada `success` do każdej odpowiedzi.
    return {'success': True, 'type': kind, 'triggerId': trigger, 'appId': APP_ID, **rest}


BAR_N = {}


def app_logic(body, user):
    """Odpowiedź „aplikacji” na interakcję. Zwraca (status, ciało) albo None (bez odpowiedzi)."""
    kind = body.get('type')
    trig = body.get('triggerId') or rid()
    action = body.get('actionId') or ''
    room = body.get('rid')
    if kind == 'viewSubmit':
        view = (body.get('payload') or {}).get('view') or {}
        state = view.get('state') or {}
        vid = view.get('id')
        if vid == 'f14-bar':
            if room and user:
                post_as(user, room, 'f14 panel: ' + json.dumps(state, ensure_ascii=False))
            return 200, interaction('contextual_bar.close', trig, view={'id': 'f14-bar'})
        name = ((state.get('name') or {}).get('name'))
        if vid == 'f14-form':
            if not name:
                return 200, {**interaction('errors', trig, viewId=vid, errors={'name': 'Pole wymagane'}),
                             'success': False}
            if name == 'slow':
                time.sleep(4)
            if name == 'fail':
                return 500, {'error': 'Aplikacja f14 rzuciła błąd przy wysłaniu'}
            if name == 'nothing':
                return None
            if room and user:
                post_as(user, room, 'f14 formularz: ' + json.dumps(state, ensure_ascii=False))
            return 200, interaction('modal.close', trig, viewId=vid)
        return 200, interaction('modal.close', trig, viewId=vid)
    if kind == 'viewClosed':
        return 200, {}
    if kind == 'actionButton':
        ctx = (body.get('payload') or {}).get('context')
        note = f'Przycisk akcji `{action}` w kontekście `{ctx}`'
        if body.get('mid'):
            note += f', wiadomość `{body["mid"]}`'
        if (body.get('payload') or {}).get('message'):
            note += f', tekst pola: `{body["payload"]["message"]}`'
        return 200, interaction('modal.open', trig, view=form_view('Z przycisku akcji', note=note))
    if kind != 'blockAction':
        return 400, {'error': 'Unknown action'}
    container = body.get('container') or {}
    in_view = container.get('type') == 'view'
    if action == 'open_modal':
        return 200, interaction('modal.open', trig, view=form_view())
    if action == 'slow':
        time.sleep(4)
        return 200, interaction('modal.open', trig, view=form_view('Po 4 s'))
    if action == 'very_slow':
        time.sleep(8)
        return 200, interaction('modal.open', trig, view=form_view('Po 8 s'))
    if action == 'slow_update':
        time.sleep(4)
        return 200, interaction('modal.update', trig, view=form_view('Zaktualizowane po 4 s'))
    if action == 'fail':
        return 500, {'error': 'Aplikacja f14 rzuciła błąd'}
    if action == 'nothing':
        return None
    if action == 'error_response':
        return 200, {'success': False}
    if action in ('noop', 'link'):
        return 200, {'success': True}
    if action == 'update':
        return 200, interaction('modal.update', trig, view=form_view(
            'Zaktualizowane', note=f'Zaktualizowano o {datetime.now().strftime("%H:%M:%S")}'))
    if action == 'push':
        return 200, interaction('modal.push', trig, view=second_view())
    if action == 'close':
        return 200, interaction('modal.close', trig, **({'viewId': container.get('id')} if in_view else {}))
    if action == 'clear':
        return 200, interaction('modal.clear', trig)
    if action == 'bar_open':
        BAR_N[user] = 1
        return 200, interaction('contextual_bar.open', trig, view=bar_view(1))
    if action == 'bar_update':
        BAR_N[user] = BAR_N.get(user, 1) + 1
        return 200, interaction('contextual_bar.update', trig, view=bar_view(BAR_N[user]))
    if action == 'bar_close':
        return 200, interaction('contextual_bar.close', trig, view={'id': 'f14-bar'})
    if action == 'banner_open':
        return 200, interaction('banner.open', trig, **banner_fields())
    if action == 'banner_close':
        return 200, interaction('banner.close', trig, viewId='f14-banner')
    if action == 'pick':
        value = (body.get('payload') or {}).get('value')
        if room and user and not in_view:
            post_as(user, room, 'f14 wartość: ' + json.dumps(value, ensure_ascii=False))
        return 200, {'success': True}
    return 200, {'success': True}


# --- Dostęp do prawdziwego serwera ----------------------------------------------------

AUTH = {}  # userId -> token (tylko w pamięci, z nagłówków żądań klientów)


def upstream(method, path, body=None, headers=None):
    conn = http.client.HTTPConnection(*ARGS.upstream_hostport, timeout=30)
    data = json.dumps(body).encode() if body is not None else None
    h = {'content-type': 'application/json', **(headers or {})}
    conn.request(method, path, body=data, headers=h)
    r = conn.getresponse()
    raw = r.read()
    conn.close()
    try:
        return r.status, json.loads(raw or b'{}')
    except ValueError:
        return r.status, {}


def as_user(user):
    return {'X-User-Id': user or '', 'X-Auth-Token': AUTH.get(user, '')}


def post_as(user, room, text, **extra):
    msg = {'rid': room, 'msg': text, **extra}
    status, res = upstream('POST', '/api/v1/chat.sendMessage', {'message': msg}, as_user(user))
    if status != 200:
        log({'kind': 'error', 'what': 'post_as', 'status': status, 'res': res})
    return res.get('message')


def inject(user, event, payload):
    """Zdarzenie `stream-notify-user` `<user>/<event>` do wszystkich połączeń tego konta."""
    msg = {'msg': 'changed', 'collection': 'stream-notify-user', 'id': 'id',
           'fields': {'eventName': f'{user}/{event}', 'args': [payload]}}
    with SOCKETS_LOCK:
        targets = [s for s in SOCKETS if s.user == user]
    for s in targets:
        s.inject(msg)
    log({'kind': 'inject', 'user': user, 'event': event, 'payload': payload, 'sockets': len(targets)})
    return len(targets)


def run_command(body, user):
    params = (body.get('params') or '').strip()
    room = body.get('roomId')
    trig = body.get('triggerId') or rid()
    arg = params.split(' ')[0] if params else ''
    cat = {'_id': 'rocket.cat', 'username': 'rocket.cat', 'name': 'Rocket.Cat'}
    if arg == 'bloki':
        post_as(user, room, 'f14 bloki', blocks=message_blocks())
    elif arg == 'okno':
        inject(user, 'uiInteraction', interaction('modal.open', trig, view=form_view('Z komendy /f14')))
    elif arg == 'panel':
        BAR_N[user] = 1
        inject(user, 'uiInteraction', interaction('contextual_bar.open', trig, view=bar_view(1)))
    elif arg == 'baner':
        inject(user, 'uiInteraction', interaction('banner.open', trig, **banner_fields()))
    elif arg == 'efem':
        inject(user, 'message', {'_id': rid(), 'rid': room, 'msg': 'f14 efemeryczna z blokami',
                                 'ts': {'$date': int(time.time() * 1000)}, 'private': True, 'u': cat,
                                 'blocks': message_blocks('efemeryczna')[:1] + [
                                     {'type': 'actions', 'blockId': 'eact', 'appId': APP_ID,
                                      'elements': [button('Otwórz okno', 'open_modal', 'eact')]}]})
    else:
        inject(user, 'message', {'_id': rid(), 'rid': room, 'private': True, 'u': cat,
                                 'ts': {'$date': int(time.time() * 1000)},
                                 'msg': 'Użycie: /f14 bloki|okno|panel|baner|efem'})
    return {'success': True}


ACTION_BUTTONS = [
    {'appId': APP_ID, 'actionId': f'btn_{c}', 'context': c, 'labelI18n': f'btn_{c}', 'category': 'default'}
    for c in ('roomAction', 'messageAction', 'messageBoxAction', 'userDropdownAction', 'roomSideBarAction')
] + [
    {'appId': APP_ID, 'actionId': 'btn_admin', 'context': 'roomAction', 'labelI18n': 'btn_admin',
     'when': {'hasOneRole': ['admin']}},
    {'appId': APP_ID, 'actionId': 'btn_direct', 'context': 'roomAction', 'labelI18n': 'btn_direct',
     'when': {'roomTypes': ['direct']}},
    {'appId': APP_ID, 'actionId': 'btn_public', 'context': 'roomAction', 'labelI18n': 'btn_public',
     'when': {'roomTypes': ['public_channel']}},
    {'appId': APP_ID, 'actionId': 'btn_all_roles', 'context': 'roomAction', 'labelI18n': 'btn_all_roles',
     'when': {'hasAllRoles': ['admin', 'user']}},
    {'appId': APP_ID, 'actionId': 'btn_msg_direct', 'context': 'messageAction', 'labelI18n': 'btn_msg_direct',
     'when': {'roomTypes': ['direct', 'direct_multiple']}},
]


LANGUAGES = {'apps': [{'id': APP_ID, 'languages': {
    'en': {'btn_roomAction': 'F14 room', 'btn_messageAction': 'F14 message', 'btn_messageBoxAction': 'F14 composer',
           'btn_userDropdownAction': 'F14 user menu', 'btn_roomSideBarAction': 'F14 sidebar',
           'btn_admin': 'F14 admins only', 'btn_direct': 'F14 direct only', 'btn_public': 'F14 public only',
           'btn_all_roles': 'F14 admin+user', 'btn_msg_direct': 'F14 message in DM', 'f14_cmd': 'Flutchat test app'},
    'pl': {'btn_roomAction': 'F14 pokój', 'btn_messageAction': 'F14 wiadomość',
           'btn_messageBoxAction': 'F14 pole wiadomości', 'btn_userDropdownAction': 'F14 menu użytkownika',
           'btn_roomSideBarAction': 'F14 lista pokoi', 'btn_admin': 'F14 tylko administratorzy',
           'btn_direct': 'F14 tylko rozmowy bezpośrednie', 'btn_public': 'F14 tylko kanały publiczne',
           'btn_all_roles': 'F14 admin+user', 'btn_msg_direct': 'F14 wiadomość w DM',
           'f14_cmd': 'Aplikacja testowa flutchat'}}}],
    'success': True}

COMMAND = {'command': 'f14', 'params': 'bloki|okno|panel|baner|efem', 'description': 'f14_cmd',
           'clientOnly': False, 'providesPreview': False, 'appId': APP_ID}


# --- Rozmowy wideo (dostawca f14) -----------------------------------------------------

def mongo(js):
    """Skrypt w mongosh kontenera bazy."""
    cmd = ['docker', 'exec', '-i', ARGS.mongo_container, 'mongosh', '--quiet', ARGS.mongo_db, '--eval', js]
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
    if r.returncode != 0:
        log({'kind': 'error', 'what': 'mongo', 'stderr': r.stderr[-500:]})
    return r.stdout.strip()


def me(user):
    status, res = upstream('GET', '/api/v1/me', None, as_user(user))
    return {'_id': user, 'username': res.get('username'), 'name': res.get('name')}


def room_info(user, room):
    status, res = upstream('GET', '/api/v1/rooms.info?roomId=' + urllib.parse.quote(room or ''), None,
                           as_user(user))
    return res.get('room') or {}


CALLS = {}  # callId -> dokument


def vc_save(call):
    CALLS[call['_id']] = call
    mongo(f'''const d = EJSON.parse({json.dumps(json.dumps(call))});
db.rocketchat_video_conference.replaceOne({{_id: d._id}}, d, {{upsert: true}});''')


def notify_room(room, event, args):
    """Zdarzenie `stream-notify-room` `<rid>/<event>` do wszystkich połączeń (jak serwer)."""
    msg = {'msg': 'changed', 'collection': 'stream-notify-room', 'id': 'id',
           'fields': {'eventName': f'{room}/{event}', 'args': args}}
    with SOCKETS_LOCK:
        targets = list(SOCKETS)
    for s in targets:
        s.inject(msg)
    log({'kind': 'notify-room', 'event': event, 'args': args, 'sockets': len(targets)})


def notify_room_messages(room, msg):
    """Nowa wiadomość w `stream-room-messages` (wpisu do bazy serwer sam nie rozsyła)."""
    frame = {'msg': 'changed', 'collection': 'stream-room-messages', 'id': 'id',
             'fields': {'eventName': room, 'args': [msg]}}
    with SOCKETS_LOCK:
        targets = list(SOCKETS)
    for s in targets:
        s.inject(frame)
    log({'kind': 'notify-room-messages', 'mid': msg['_id'], 'sockets': len(targets)})


def vc_bump_message(call):
    """Klient odświeża blok rozmowy, gdy zmienia się wiadomość; nowy `_updatedAt` wystarcza.

    Zmiany wpisane wprost do bazy serwer 9.1.2 nie rozsyła, więc emulator sam wysyła
    `<rid>/videoconf` z identyfikatorem rozmowy, tak jak `VideoConf.notifyVideoConfUpdate`.
    """
    notify_room(call['rid'], 'videoconf', [call['_id']])
    mid = (call.get('messages') or {}).get('started')
    if mid:
        mongo(f'''db.rocketchat_message.updateOne({{_id: {json.dumps(mid)}}},
{{$set: {{_updatedAt: new Date()}}}});''')


def ms():
    return {'$date': int(time.time() * 1000)}


def vc_start(body, user):
    room = body.get('roomId')
    info = room_info(user, room)
    if not info:
        return 400, {'success': False, 'error': 'invalid-room'}
    if SCENARIO.get('vc_fail'):
        return 400, {'success': False, 'error': SCENARIO['vc_fail']}
    creator = me(user)
    call_id = rid()
    direct = info.get('t') == 'd' and len(info.get('uids') or []) == 2
    call = {'_id': call_id, 'type': 'direct' if direct else 'videoconference', 'rid': room,
            'users': [], 'messages': {}, 'status': 0 if direct else 1, 'createdBy': creator,
            'createdAt': ms(), '_updatedAt': ms(), 'providerName': 'f14', 'providerData': {},
            'title': body.get('title') or info.get('fname') or info.get('name') or '',
            'anonymousUsers': 0, 'ringing': bool(direct and body.get('allowRinging'))}
    call['url'] = f'http://127.0.0.1:{ARGS.port}/f14-call/{call_id}'
    msg_id = rid()
    msg = {'_id': msg_id, 'rid': room, 't': 'videoconf', 'msg': '', 'groupable': False,
           'u': creator, 'ts': ms(), '_updatedAt': ms(),
           'blocks': [{'type': 'video_conf', 'blockId': call_id, 'callId': call_id, 'appId': 'videoconf-core'}]}
    call['messages'] = {'started': msg_id}
    vc_save(call)
    mongo(f'''const m = EJSON.parse({json.dumps(json.dumps(msg))});
db.rocketchat_message.insertOne(m);
db.rocketchat_room.updateOne({{_id: m.rid}}, {{$set: {{lastMessage: m, lm: m.ts}}, $inc: {{msgs: 1}}}});''')
    notify_room_messages(room, msg)
    if direct:
        threading.Thread(target=vc_expire, args=(call_id,), daemon=True).start()
    data = {'type': call['type'], 'callId': call_id, 'rid': room, 'providerName': 'f14'}
    if direct:
        # Jak `VideoConfService.startDirect`: klient dzwoni do `calleeId` sam (notify-user).
        data['calleeId'] = next(u for u in info['uids'] if u != creator['_id'])
    else:
        data['url'] = call['url'] + '?user=' + urllib.parse.quote(creator.get('username') or '')
    return 200, {'data': data, 'success': True}


def vc_expire(call_id):
    time.sleep(SCENARIO.get('vc_expire', 40))
    call = CALLS.get(call_id)
    if call and call['status'] == 0:
        call['status'] = 2
        call['endedAt'] = ms()
        vc_save(call)
        vc_bump_message(call)
        log({'kind': 'videoconf', 'name': 'expired', 'callId': call_id})


def vc_join(body, user):
    call = CALLS.get(body.get('callId'))
    if not call:
        return 400, {'success': False, 'error': 'invalid-call'}
    if call['status'] > 1:
        return 400, {'success': False, 'error': 'call-ended'}
    who = me(user)
    if all(u.get('_id') != user for u in call['users']):
        call['users'].append({**who, 'ts': ms()})
    if call['type'] == 'direct':
        call['status'] = 1
    vc_save(call)
    vc_bump_message(call)
    state = body.get('state') or {}
    q = urllib.parse.urlencode({'user': who.get('username') or '', 'mic': state.get('mic'),
                                'cam': state.get('cam')})
    return 200, {'url': f'{call["url"]}?{q}', 'providerName': 'f14', 'success': True}


def vc_cancel(body, user):
    call = CALLS.get(body.get('callId'))
    if not call:
        return 400, {'success': False, 'error': 'invalid-call'}
    if call['status'] == 0:
        call['status'] = 3
        call['endedAt'] = ms()
        call['endedBy'] = me(user)
        vc_save(call)
        vc_bump_message(call)
    return 200, {'success': True}


def vc_end(call_id, decline=False):
    call = CALLS.get(call_id)
    if not call:
        return False
    call['status'] = 4 if decline else 3
    call['endedAt'] = ms()
    vc_save(call)
    vc_bump_message(call)
    return True


def vc_info(query):
    call = CALLS.get(query.get('callId', [''])[0])
    if not call:
        return 400, {'success': False, 'error': 'invalid-call'}
    return 200, {**call, 'capabilities': {'mic': True, 'cam': True, 'title': True}, 'success': True}


def call_page(call_id, query):
    esc = lambda s: s.replace('&', '&amp;').replace('<', '&lt;')
    user = esc(query.get('user', ['?'])[0])
    mic = esc(query.get('mic', ['?'])[0])
    cam = esc(query.get('cam', ['?'])[0])
    call = CALLS.get(call_id)
    status = call['status'] if call else 'brak'
    return f'''<!doctype html><meta charset="utf-8"><title>Rozmowa f14 {esc(call_id)}</title>
<body style="font-family:sans-serif;background:#1f2329;color:#fff;padding:2em">
<h1>Rozmowa f14 (zamiast wideo)</h1>
<p>callId: <b>{esc(call_id)}</b>, status: {status}</p>
<p>użytkownik: <b>{user}</b>, mikrofon: {mic}, kamera: {cam}</p>
<form method="post" action="/f14-call/{esc(call_id)}/end"><button>Zakończ rozmowę</button></form>
</body>'''.encode()


# --- WebSocket: przekazywanie i wstrzykiwanie -----------------------------------------

def recv_exact(sock, n):
    buf = b''
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise ConnectionError('eof')
        buf += chunk
    return buf


def read_frame(sock):
    """Jedna ramka WebSocket: (surowe bajty, fin, opcode, ładunek bez maski)."""
    head = recv_exact(sock, 2)
    b1, b2 = head
    length = b2 & 0x7F
    ext = b''
    if length == 126:
        ext = recv_exact(sock, 2)
        length = struct.unpack('>H', ext)[0]
    elif length == 127:
        ext = recv_exact(sock, 8)
        length = struct.unpack('>Q', ext)[0]
    mask = recv_exact(sock, 4) if b2 & 0x80 else b''
    payload = recv_exact(sock, length)
    raw = head + ext + mask + payload
    if mask:
        payload = bytes(c ^ mask[i % 4] for i, c in enumerate(payload))
    return raw, bool(b1 & 0x80), b1 & 0x0F, payload


def text_frame(data):
    data = data.encode()
    n = len(data)
    if n < 126:
        head = struct.pack('>BB', 0x81, n)
    elif n < 65536:
        head = struct.pack('>BBH', 0x81, 126, n)
    else:
        head = struct.pack('>BBQ', 0x81, 127, n)
    return head + data


class WsBridge:
    def __init__(self, client, server, sockjs, ua):
        self.client = client
        self.server = server
        self.sockjs = sockjs
        self.ua = ua
        self.user = None
        self.lock = threading.Lock()
        self.alive = True

    def inject(self, msg):
        text = json.dumps(msg)
        if self.sockjs:
            text = 'a' + json.dumps([text])
        with self.lock:
            try:
                self.client.sendall(text_frame(text))
            except OSError:
                self.alive = False

    def _watch(self, text):
        msgs = []
        if self.sockjs:
            if text.startswith('a'):
                try:
                    msgs = [json.loads(m) for m in json.loads(text[1:])]
                except ValueError:
                    return
        else:
            try:
                msgs = [json.loads(text)]
            except ValueError:
                return
        for m in msgs:
            if isinstance(m, dict) and m.get('msg') == 'result' and isinstance(m.get('result'), dict):
                r = m['result']
                if 'token' in r and 'id' in r:
                    self.user = r['id']
                    AUTH.setdefault(self.user, r['token'])
                    log({'kind': 'ws-login', 'user': self.user, 'ua': self.ua})

    def server_to_client(self):
        fragments = b''
        try:
            while self.alive:
                raw, fin, op, payload = read_frame(self.server)
                if op in (0x1, 0x0):
                    fragments += payload
                    if fin:
                        self._watch(fragments.decode('utf-8', 'replace'))
                        fragments = b''
                with self.lock:
                    self.client.sendall(raw)
                if op == 0x8:
                    break
        except (OSError, ConnectionError):
            pass
        self.close()

    def client_to_server(self):
        try:
            while self.alive:
                data = self.client.recv(65536)
                if not data:
                    break
                self.server.sendall(data)
        except OSError:
            pass
        self.close()

    def close(self):
        self.alive = False
        for s in (self.client, self.server):
            try:
                s.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
        with SOCKETS_LOCK:
            if self in SOCKETS:
                SOCKETS.remove(self)


class _Prefixed:
    def __init__(self, sock, prefix):
        self.sock = sock
        self.prefix = prefix

    def recv(self, n):
        if self.prefix:
            out, self.prefix = self.prefix[:n], self.prefix[n:]
            return out
        return self.sock.recv(n)

    def sendall(self, data):
        return self.sock.sendall(data)

    def shutdown(self, how):
        return self.sock.shutdown(how)


# --- HTTP -----------------------------------------------------------------------------

class Handler(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def log_message(self, fmt, *args):
        pass

    def _body(self):
        n = int(self.headers.get('content-length') or 0)
        if n:
            return self.rfile.read(n)
        if 'chunked' in (self.headers.get('transfer-encoding') or ''):
            out = b''
            while True:
                size = int(self.rfile.readline().strip() or b'0', 16)
                if size == 0:
                    self.rfile.readline()
                    break
                out += self.rfile.read(size)
                self.rfile.readline()
            return out
        return b''

    def _send(self, status, body, ctype='application/json'):
        data = body if isinstance(body, bytes) else json.dumps(body, ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header('content-type', ctype)
        self.send_header('content-length', str(len(data)))
        self.send_header('cache-control', 'no-store')
        self.end_headers()
        self.wfile.write(data)

    def _client(self):
        ua = self.headers.get('user-agent') or ''
        return 'web' if 'Mozilla' in ua else ('flutchat' if 'Dart' in ua or 'flutchat' in ua.lower() else ua[:40])

    def _remember(self):
        user = self.headers.get('x-user-id')
        tok = self.headers.get('x-auth-token')
        if user and tok:
            AUTH[user] = tok
        return user

    def handle_any(self):
        if (self.headers.get('upgrade') or '').lower() == 'websocket':
            return self.websocket()
        parsed = urllib.parse.urlsplit(self.path)
        path = parsed.path
        query = urllib.parse.parse_qs(parsed.query)
        user = self._remember()
        raw = self._body()
        body = {}
        if raw and 'json' in (self.headers.get('content-type') or ''):
            try:
                body = json.loads(raw)
            except ValueError:
                body = {}
        client = self._client()
        m = self.command

        if path == f'/api/apps/ui.interaction/{APP_ID}' and m == 'POST':
            log({'kind': 'interaction', 'client': client, 'user': user, 'body': body})
            delay = SCENARIO.get('delay') or 0
            if delay:
                time.sleep(delay)
            res = app_logic(body, user)
            if res is None:
                time.sleep(SCENARIO.get('hang', 120))
                self.close_connection = True
                return
            status, out = res
            log({'kind': 'interaction-response', 'client': client, 'status': status, 'body': out})
            return self._send(status, out)
        if path == '/api/apps/actionButtons' and m == 'GET':
            return self._send(200, ACTION_BUTTONS)
        if path == '/api/apps/languages' and m == 'GET':
            return self._send(200, LANGUAGES)
        if path == '/api/v1/commands.run' and m == 'POST' and body.get('command') == 'f14':
            log({'kind': 'command', 'client': client, 'user': user, 'body': body})
            return self._send(200, run_command(body, user))
        if path.startswith('/api/v1/video-conference.') and ARGS.videoconf:
            name = path.rsplit('.', 1)[1]
            log({'kind': 'videoconf', 'client': client, 'user': user, 'name': name, 'body': body,
                 'query': {k: v[0] for k, v in query.items()}})
            if name == 'providers':
                return self._send(200, {'data': [{'key': 'f14', 'label': 'F14 (emulator)'}], 'success': True})
            if name == 'capabilities':
                return self._send(200, {'providerName': 'f14',
                                        'capabilities': {'mic': True, 'cam': True, 'title': True},
                                        'success': True})
            if name == 'start':
                return self._send(*vc_start(body, user))
            if name == 'join':
                return self._send(*vc_join(body, user))
            if name == 'cancel':
                return self._send(*vc_cancel(body, user))
            if name == 'info':
                return self._send(*vc_info(query))
        if path.startswith('/f14-call/'):
            parts = path.split('/')
            if len(parts) >= 4 and parts[3] == 'end' and m == 'POST':
                vc_end(parts[2])
                log({'kind': 'videoconf', 'name': 'end-page', 'callId': parts[2]})
            return self._send(200, call_page(parts[2], query), 'text/html; charset=utf-8')
        if path == '/f14-control' and m == 'POST':
            if 'inject' in body:
                i = body.pop('inject')
                inject(i['user'], i['event'], i['payload'])
            if 'modal' in body:
                # {'modal': {'user': ..., 'drop': [blockId, ...]}}: okno f14-form bez wskazanych bloków
                mo = body.pop('modal')
                v = form_view('Test web')
                v['blocks'] = [b for b in v['blocks'] if b.get('blockId') not in mo.get('drop', [])]
                inject(mo['user'], 'uiInteraction', interaction('modal.open', rid(), view=v))
            SCENARIO.update(body)
            if 'end' in body:
                vc_end(body['end'], decline=bool(body.get('decline')))
            return self._send(200, {'scenario': SCENARIO, 'sockets': [
                {'user': s.user, 'ua': s.ua, 'sockjs': s.sockjs} for s in SOCKETS]})

        # Przekazanie do serwera.
        headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP}
        conn = http.client.HTTPConnection(*ARGS.upstream_hostport, timeout=120)
        try:
            conn.request(m, self.path, body=raw or None, headers=headers)
            r = conn.getresponse()
            data = r.read()
            status, resp_headers = r.status, r.getheaders()
        except OSError as e:
            return self._send(502, {'error': str(e)})
        finally:
            conn.close()
        if path.endswith('/meteor_runtime_config.js'):
            data = data.replace(f'"ROOT_URL":"{ARGS.root_url}"'.encode(),
                                f'"ROOT_URL":"http://127.0.0.1:{ARGS.port}"'.encode())
        if path == '/api/v1/commands.list' and status == 200:
            try:
                j = json.loads(data)
                j['commands'] = [c for c in j.get('commands', []) if c.get('command') != 'f14'] + [COMMAND]
                j['total'] = len(j['commands'])
                j['count'] = len(j['commands'])
                data = json.dumps(j).encode()
            except ValueError:
                pass
        self.send_response(status)
        for k, v in resp_headers:
            if k.lower() in HOP:
                continue
            self.send_header(k, v)
        self.send_header('content-length', str(len(data)))
        self.end_headers()
        if m != 'HEAD':
            self.wfile.write(data)

    do_GET = do_POST = do_PUT = do_DELETE = do_PATCH = do_OPTIONS = do_HEAD = handle_any

    def websocket(self):
        server = socket.create_connection(ARGS.upstream_hostport)
        lines = [f'{self.command} {self.path} HTTP/1.1']
        for k, v in self.headers.items():
            if k.lower() == 'sec-websocket-extensions':
                continue  # bez kompresji, żeby dało się czytać i wstrzykiwać ramki
            lines.append(f'{k}: {v}')
        server.sendall(('\r\n'.join(lines) + '\r\n\r\n').encode())
        resp = b''
        while b'\r\n\r\n' not in resp:
            chunk = server.recv(4096)
            if not chunk:
                return
            resp += chunk
        head, rest = resp.split(b'\r\n\r\n', 1)
        self.connection.sendall(head + b'\r\n\r\n')
        if b' 101 ' not in head.split(b'\r\n')[0]:
            self.close_connection = True
            return
        bridge = WsBridge(self.connection, server, '/sockjs/' in self.path, self._client())
        if rest:
            bridge.server = _Prefixed(server, rest)
        with SOCKETS_LOCK:
            SOCKETS.append(bridge)
        t = threading.Thread(target=bridge.server_to_client, daemon=True)
        t.start()
        bridge.client_to_server()
        t.join(timeout=1)
        self.close_connection = True


def main():
    global ARGS
    p = argparse.ArgumentParser()
    p.add_argument('--port', type=int, default=3299)
    p.add_argument('--upstream', default='127.0.0.1:3200')
    p.add_argument('--root-url', default='http://localhost:3200')
    p.add_argument('--log', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'interactions.jsonl'))
    p.add_argument('--mongo-container', default='flutchat-f11-mongodb-1')
    p.add_argument('--mongo-db', default='rocketchat')
    p.add_argument('--no-videoconf', dest='videoconf', action='store_false')
    ARGS = p.parse_args()
    host, port = ARGS.upstream.split(':')
    ARGS.upstream_hostport = (host, int(port))
    srv = ThreadingHTTPServer(('127.0.0.1', ARGS.port), Handler)
    srv.daemon_threads = True
    print(f'emulator: http://127.0.0.1:{ARGS.port} -> {ARGS.upstream}, dziennik {ARGS.log}', flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == '__main__':
    main()
