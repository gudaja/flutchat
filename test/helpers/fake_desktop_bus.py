#!/usr/bin/env python3
"""Atrapa usług pulpitu na sesji D-Bus do testów na żywo (integration_test/linux_*).

    python3 test/helpers/fake_desktop_bus.py <log.jsonl> [--no-notifications] [--no-tray]
        [--text-scale SKALA]

Udaje:
- demona powiadomień `org.freedesktop.Notifications` (Notify, CloseNotification, sygnały
  ActionInvoked i NotificationClosed),
- obserwatora zasobnika `org.kde.StatusNotifierWatcher` (rejestracja ikon StatusNotifierItem),
- słuchacza `com.canonical.Unity.LauncherEntry` (licznik w doku),
- z `--text-scale` portal ustawień `org.freedesktop.portal.Settings` z powiększeniem tekstu
  (`text-scaling-factor`). Flutter na Linuksie czyta je z portalu, a bez portalu zostaje przy
  100% (gsettings nie pomaga, bo silnik uznaje portal za dostępny, zanim o coś zapyta).

Każde zdarzenie to wiersz JSON w pliku logu. Sterowanie z testu (interfejs `org.flutchat.TestBus`
na /org/freedesktop/Notifications): `Invoke(u id, s action)` udaje kliknięcie (akcja `default`),
`Dismiss(u id)` zamknięcie przez użytkownika.

Uruchamiać tylko we własnej sesji (`dbus-run-session`), nigdy na sesji pulpitu.
"""
import json
import sys

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

NOTIFY_IFACE = 'org.freedesktop.Notifications'
NOTIFY_PATH = '/org/freedesktop/Notifications'
WATCHER_IFACE = 'org.kde.StatusNotifierWatcher'
TEST_IFACE = 'org.flutchat.TestBus'
PORTAL_NAME = 'org.freedesktop.portal.Desktop'
PORTAL_PATH = '/org/freedesktop/portal/desktop'
SETTINGS_IFACE = 'org.freedesktop.portal.Settings'


def plain(value):
    """Wartość D-Bus jako typ JSON."""
    if isinstance(value, (dbus.Boolean,)):
        return bool(value)
    if isinstance(value, (dbus.Byte, dbus.Int16, dbus.Int32, dbus.Int64, dbus.UInt16,
                          dbus.UInt32, dbus.UInt64)):
        return int(value)
    if isinstance(value, dbus.Double):
        return float(value)
    if isinstance(value, (dbus.String, dbus.ObjectPath, dbus.Signature)):
        return str(value)
    if isinstance(value, dbus.Dictionary):
        return {str(k): plain(v) for k, v in value.items()}
    if isinstance(value, (dbus.Array, dbus.Struct, list, tuple)):
        if len(value) > 64:
            return f'<{len(value)} elementów>'
        return [plain(v) for v in value]
    return value


class Log:
    def __init__(self, path):
        self.file = open(path, 'a', buffering=1, encoding='utf-8')

    def write(self, **event):
        self.file.write(json.dumps(event, ensure_ascii=False) + '\n')


class Notifications(dbus.service.Object):
    def __init__(self, bus, log):
        super().__init__(bus, NOTIFY_PATH)
        self.log = log
        self.next_id = 1
        self.open = set()

    @dbus.service.method(NOTIFY_IFACE, out_signature='as')
    def GetCapabilities(self):
        return ['actions', 'body', 'sound', 'persistence']

    @dbus.service.method(NOTIFY_IFACE, out_signature='ssss')
    def GetServerInformation(self):
        return ('atrapa-flutchat', 'flutchat', '1.0', '1.2')

    @dbus.service.method(NOTIFY_IFACE, in_signature='susssasa{sv}i', out_signature='u')
    def Notify(self, app_name, replaces_id, app_icon, summary, body, actions, hints, timeout):
        if replaces_id and replaces_id in self.open:
            nid = int(replaces_id)
        else:
            nid = self.next_id
            self.next_id += 1
        self.open.add(nid)
        self.log.write(event='Notify', id=nid, replaces=int(replaces_id), app=str(app_name),
                       summary=str(summary), body=str(body), actions=plain(actions),
                       hints={k: plain(v) for k, v in hints.items() if k != 'image-data'},
                       timeout=int(timeout))
        return dbus.UInt32(nid)

    @dbus.service.method(NOTIFY_IFACE, in_signature='u')
    def CloseNotification(self, nid):
        self.log.write(event='Close', id=int(nid))
        if int(nid) in self.open:
            self.open.discard(int(nid))
            self.NotificationClosed(nid, dbus.UInt32(3))

    @dbus.service.signal(NOTIFY_IFACE, signature='uu')
    def NotificationClosed(self, nid, reason):
        pass

    @dbus.service.signal(NOTIFY_IFACE, signature='us')
    def ActionInvoked(self, nid, action):
        pass

    @dbus.service.method(TEST_IFACE, in_signature='us')
    def Invoke(self, nid, action):
        self.log.write(event='Invoke', id=int(nid), action=str(action))
        self.ActionInvoked(nid, action)
        self.open.discard(int(nid))
        self.NotificationClosed(nid, dbus.UInt32(2))

    @dbus.service.method(TEST_IFACE, in_signature='u')
    def Dismiss(self, nid):
        self.open.discard(int(nid))
        self.NotificationClosed(nid, dbus.UInt32(2))


class Watcher(dbus.service.Object):
    def __init__(self, bus, log):
        super().__init__(bus, '/StatusNotifierWatcher')
        self.log = log
        self.items = []

    @dbus.service.method(WATCHER_IFACE, in_signature='s', sender_keyword='sender')
    def RegisterStatusNotifierItem(self, service, sender=None):
        self.items.append(str(service))
        self.log.write(event='RegisterItem', service=str(service), sender=str(sender))
        self.StatusNotifierItemRegistered(service)

    @dbus.service.method(WATCHER_IFACE, in_signature='s')
    def RegisterStatusNotifierHost(self, service):
        pass

    @dbus.service.signal(WATCHER_IFACE, signature='s')
    def StatusNotifierItemRegistered(self, service):
        pass

    @dbus.service.method(dbus.PROPERTIES_IFACE, in_signature='ss', out_signature='v')
    def Get(self, interface, prop):
        return self.GetAll(interface)[prop]

    @dbus.service.method(dbus.PROPERTIES_IFACE, in_signature='s', out_signature='a{sv}')
    def GetAll(self, interface):
        return {
            'RegisteredStatusNotifierItems': dbus.Array(self.items, signature='s'),
            'IsStatusNotifierHostRegistered': True,
            'ProtocolVersion': dbus.Int32(0),
        }


class PortalSettings(dbus.service.Object):
    def __init__(self, bus, log, text_scale):
        super().__init__(bus, PORTAL_PATH)
        self.log = log
        # Silnik czyta każdy klucz osobno i przy braku któregoś rezygnuje z portalu.
        self.values = {
            'org.freedesktop.appearance': {'color-scheme': dbus.UInt32(0)},
            'org.gnome.desktop.a11y.interface': {'high-contrast': dbus.Boolean(False)},
            'org.gnome.desktop.interface': {
                'clock-format': dbus.String('24h'),
                'cursor-blink': dbus.Boolean(True),
                'cursor-blink-time': dbus.Int32(1200),
                'cursor-size': dbus.Int32(24),
                'enable-animations': dbus.Boolean(True),
                'gtk-theme': dbus.String('Adwaita'),
                'text-scaling-factor': dbus.Double(text_scale),
            },
        }

    @dbus.service.method(SETTINGS_IFACE, in_signature='as', out_signature='a{sa{sv}}')
    def ReadAll(self, namespaces):
        self.log.write(event='PortalReadAll', namespaces=plain(namespaces))
        return dbus.Dictionary({
            ns: dbus.Dictionary(keys, signature='sv')
            for ns, keys in self.values.items()
            if not namespaces or ns in namespaces
        }, signature='sa{sv}')

    @dbus.service.method(SETTINGS_IFACE, in_signature='ss', out_signature='v')
    def Read(self, namespace, key):
        self.log.write(event='PortalRead', namespace=str(namespace), key=str(key))
        try:
            value = self.values[namespace][key]
        except KeyError:
            raise dbus.exceptions.DBusException(
                'brak ustawienia', name='org.freedesktop.portal.Error.NotFound')
        # Jak prawdziwy portal: `Read` zwraca wartość opakowaną dwa razy (v w v).
        return type(value)(value, variant_level=2)

    @dbus.service.signal(SETTINGS_IFACE, signature='ssv')
    def SettingChanged(self, namespace, key, value):
        pass

    @dbus.service.method(dbus.PROPERTIES_IFACE, in_signature='ss', out_signature='v')
    def Get(self, interface, prop):
        return self.GetAll(interface)[prop]

    @dbus.service.method(dbus.PROPERTIES_IFACE, in_signature='s', out_signature='a{sv}')
    def GetAll(self, interface):
        return {'version': dbus.UInt32(2)}


def main():
    args = sys.argv[1:]
    log = Log(args[0])
    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    keep = []
    if '--no-notifications' not in args:
        keep.append(dbus.service.BusName(NOTIFY_IFACE, bus))
        keep.append(Notifications(bus, log))
    if '--no-tray' not in args:
        keep.append(dbus.service.BusName(WATCHER_IFACE, bus))
        keep.append(Watcher(bus, log))
    if '--text-scale' in args:
        scale = float(args[args.index('--text-scale') + 1])
        keep.append(dbus.service.BusName(PORTAL_NAME, bus))
        keep.append(PortalSettings(bus, log, scale))

    def launcher(uri, props, sender=None):
        log.write(event='Launcher', uri=str(uri), props=plain(props))

    bus.add_signal_receiver(launcher, signal_name='Update',
                            dbus_interface='com.canonical.Unity.LauncherEntry',
                            sender_keyword='sender')
    log.write(event='Ready')
    GLib.MainLoop().run()


if __name__ == '__main__':
    main()
