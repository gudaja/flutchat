import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutchat/src/notifications/notification_platform.dart';
import 'package:flutchat/src/notifications/notification_texts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    as fln;
import 'package:shared_preferences/shared_preferences.dart';

/// Kanał powiadomień o wiadomościach na Androidzie.
const androidChannelId = 'wiadomosci';

/// Kategoria iOS/macOS z polem odpowiedzi.
const darwinReplyCategory = 'odpowiedz';

/// Identyfikator aplikacji dla powiadomień Windows (AUMID) i GUID aktywatora COM; zmiana
/// GUID-u osieroca powiadomienia w Centrum akcji.
const windowsAppUserModelId = 'io.github.gudaja.flutchat';
const windowsActivatorGuid = '6f3d6c2e-1b4a-4f1e-9d38-7c5a2b9e4a51';

/// Ikona w powiadomieniach Windows: plik obok programu (`windows/CMakeLists.txt`).
String windowsNotificationIcon(String executable) => [
  File(executable).parent.path,
  'data',
  'app_icon.ico',
].join(Platform.pathSeparator);

/// Na Windows akcja zwraca tylko swoje `arguments`, więc niosą one też dane powiadomienia.
const _windowsReplyPrefix = 'odpowiedz:';

/// Port głównego izolatu, do którego izolat w tle przekazuje odpowiedzi z powiadomień.
const _mainPortName = 'flutchat.powiadomienia';

/// Odpowiedzi z czasu, gdy aplikacja nie działała (Android, iOS: izolat w tle).
const _pendingKey = 'powiadomienia.oczekujace';

/// Odpowiedź starsza niż ten czas nie zostanie już wysłana.
const _pendingMaxAge = Duration(hours: 24);

/// Powiadomienia przez `flutter_local_notifications`: Android, iOS, macOS, Linux (D-Bus
/// `org.freedesktop.Notifications`) i Windows.
///
/// Szybka odpowiedź: Android, iOS, macOS i Windows. Linux jej nie ma (specyfikacja nie zna pola
/// tekstowego, a wtyczka nie obsługuje rozszerzenia KDE).
class LocalNotificationsPlatform implements NotificationPlatform {
  LocalNotificationsPlatform({
    fln.FlutterLocalNotificationsPlugin? plugin,
    TargetPlatform? platform,
  }) : _plugin = plugin ?? fln.FlutterLocalNotificationsPlugin(),
       _platform = platform ?? defaultTargetPlatform;

  final fln.FlutterLocalNotificationsPlugin _plugin;
  final TargetPlatform _platform;
  final _responses = StreamController<NotificationResponse>.broadcast();
  ReceivePort? _port;
  NotificationTexts _texts = NotificationTexts.polish;

  /// Linux: demon interpretuje treść jako znaczniki (`body-markup`), więc `<`, `>` i `&`
  /// z wiadomości trzeba zamienić na encje; inaczej obcy tekst wstawiłby link albo obrazek.
  bool _linuxBodyMarkup = false;

  @override
  NotificationCapabilities get capabilities => NotificationCapabilities(
    reply: _platform != TargetPlatform.linux,
    asksPermission: switch (_platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS => true,
      _ => false,
    },
  );

  @override
  Future<bool> initialize(NotificationTexts texts) async {
    _texts = texts;
    final ok = _platform == TargetPlatform.linux
        ? await _guardedOnLinux(() => _initializePlugin(texts))
        : await _initializePlugin(texts);
    if (!ok) return false;
    if (_platform == TargetPlatform.android ||
        _platform == TargetPlatform.iOS) {
      _listenToBackgroundIsolate();
    }
    return true;
  }

  @override
  void updateTexts(NotificationTexts texts) {
    _texts = texts;
    // Istniejący kanał Androida zmienia nazwę tylko przy ponownym utworzeniu z tym samym id.
    if (_platform == TargetPlatform.android) {
      unawaited(
        _plugin
            .resolvePlatformSpecificImplementation<
              fln.AndroidFlutterLocalNotificationsPlugin
            >()
            ?.createNotificationChannel(
              fln.AndroidNotificationChannel(
                androidChannelId,
                texts.channelName,
                description: texts.channelDescription,
                importance: fln.Importance.high,
              ),
            ),
      );
    }
  }

  Future<bool> _initializePlugin(NotificationTexts texts) async {
    final ok = await _plugin.initialize(
      settings: fln.InitializationSettings(
        android: const fln.AndroidInitializationSettings('ic_stat_flutchat'),
        iOS: _darwinSettings(texts),
        macOS: _darwinSettings(texts),
        linux: fln.LinuxInitializationSettings(defaultActionName: texts.open),
        windows: fln.WindowsInitializationSettings(
          appName: texts.appName,
          appUserModelId: windowsAppUserModelId,
          guid: windowsActivatorGuid,
          iconPath: _platform == TargetPlatform.windows
              ? windowsNotificationIcon(Platform.resolvedExecutable)
              : null,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => _responses.add(convert(r)),
      onDidReceiveBackgroundNotificationResponse: notificationBackgroundHandler,
    );
    if (ok != true) return false;
    if (_platform == TargetPlatform.linux) {
      // Wtyczka nie sprawdza demona przy starcie; bez niego to wywołanie rzuci.
      final caps = await _plugin
          .resolvePlatformSpecificImplementation<
            fln.LinuxFlutterLocalNotificationsPlugin
          >()
          ?.getCapabilities();
      _linuxBodyMarkup = caps?.bodyMarkup ?? false;
    }
    return true;
  }

  /// Linux: wtyczka łączy się z D-Bus w tle (subskrypcja sygnałów) i bez sesji D-Bus jej błąd
  /// nie trafia do wywołującego, tylko jako nieobsłużony. W osobnej strefie pierwszy błąd
  /// kończy start (brak usługi), a późniejsze idą do logu.
  Future<bool> _guardedOnLinux(Future<bool> Function() start) {
    final result = Completer<bool>();
    runZonedGuarded(
      () async {
        final ok = await start();
        if (!result.isCompleted) result.complete(ok);
      },
      (error, stackTrace) {
        if (!result.isCompleted) {
          result.completeError(error, stackTrace);
        } else {
          debugPrint('Powiadomienia: D-Bus (${error.runtimeType})');
        }
      },
    );
    return result.future;
  }

  fln.DarwinInitializationSettings _darwinSettings(NotificationTexts texts) =>
      fln.DarwinInitializationSettings(
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
        notificationCategories: [
          fln.DarwinNotificationCategory(
            darwinReplyCategory,
            actions: [
              fln.DarwinNotificationAction.text(
                replyActionId,
                texts.reply,
                buttonTitle: texts.reply,
                placeholder: texts.replyPlaceholder,
              ),
            ],
          ),
        ],
      );

  void _listenToBackgroundIsolate() {
    final port = _port = ReceivePort();
    IsolateNameServer.removePortNameMapping(_mainPortName);
    IsolateNameServer.registerPortWithName(port.sendPort, _mainPortName);
    port.listen((message) {
      if (message is Map) _responses.add(_fromMap(message));
    });
  }

  @override
  Future<NotificationPermission> checkPermission() async {
    switch (_platform) {
      case TargetPlatform.android:
        final enabled = await _android?.areNotificationsEnabled();
        return enabled == true
            ? NotificationPermission.granted
            : NotificationPermission.notDetermined;
      case TargetPlatform.iOS:
        final options = await _ios?.checkPermissions();
        return options?.isEnabled == true
            ? NotificationPermission.granted
            : NotificationPermission.notDetermined;
      case TargetPlatform.macOS:
        final options = await _macos?.checkPermissions();
        return options?.isEnabled == true
            ? NotificationPermission.granted
            : NotificationPermission.notDetermined;
      default:
        return NotificationPermission.granted;
    }
  }

  @override
  Future<NotificationPermission> requestPermission() async {
    final granted = switch (_platform) {
      TargetPlatform.android =>
        await _android?.requestNotificationsPermission(),
      TargetPlatform.iOS => await _ios?.requestPermissions(
        alert: true,
        sound: true,
        badge: true,
      ),
      TargetPlatform.macOS => await _macos?.requestPermissions(
        alert: true,
        sound: true,
        badge: true,
      ),
      _ => true,
    };
    return granted == true
        ? NotificationPermission.granted
        : NotificationPermission.denied;
  }

  fln.AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        fln.AndroidFlutterLocalNotificationsPlugin
      >();
  fln.IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        fln.IOSFlutterLocalNotificationsPlugin
      >();
  fln.MacOSFlutterLocalNotificationsPlugin? get _macos => _plugin
      .resolvePlatformSpecificImplementation<
        fln.MacOSFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> show(SystemNotification n) => _plugin.show(
    id: n.id,
    title: n.title,
    body: _platform == TargetPlatform.linux && _linuxBodyMarkup
        ? escapeMarkup(n.body)
        : n.body,
    payload: n.payload,
    notificationDetails: details(n, _texts),
  );

  /// Tekst jako treść ze znacznikami specyfikacji Desktop Notifications.
  @visibleForTesting
  static String escapeMarkup(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  /// Szczegóły dla każdej platformy (osobno, żeby dało się je sprawdzić w testach).
  @visibleForTesting
  static fln.NotificationDetails details(
    SystemNotification n,
    NotificationTexts texts,
  ) => fln.NotificationDetails(
    android: fln.AndroidNotificationDetails(
      androidChannelId,
      texts.channelName,
      channelDescription: texts.channelDescription,
      importance: fln.Importance.high,
      priority: fln.Priority.high,
      category: fln.AndroidNotificationCategory.message,
      groupKey: n.threadKey,
      number: n.count,
      silent: n.silent,
      actions: [
        if (n.allowReply)
          fln.AndroidNotificationAction(
            replyActionId,
            texts.reply,
            inputs: [
              fln.AndroidNotificationActionInput(label: texts.replyPlaceholder),
            ],
          ),
      ],
    ),
    iOS: _darwinDetails(n),
    macOS: _darwinDetails(n),
    linux: fln.LinuxNotificationDetails(
      category: fln.LinuxNotificationCategory.imReceived,
      defaultActionName: texts.open,
      suppressSound: n.silent,
      sound: n.silent ? null : fln.ThemeLinuxSound('message-new-instant'),
    ),
    windows: fln.WindowsNotificationDetails(
      audio: n.silent ? fln.WindowsNotificationAudio.silent() : null,
      inputs: [
        if (n.allowReply)
          fln.WindowsTextInput(
            id: replyActionId,
            placeHolderContent: texts.replyPlaceholder,
          ),
      ],
      actions: [
        if (n.allowReply)
          fln.WindowsAction(
            content: texts.reply,
            arguments: '$_windowsReplyPrefix${n.payload}',
            inputId: replyActionId,
          ),
      ],
    ),
  );

  static fln.DarwinNotificationDetails _darwinDetails(SystemNotification n) =>
      fln.DarwinNotificationDetails(
        presentSound: !n.silent,
        threadIdentifier: n.threadKey,
        categoryIdentifier: n.allowReply ? darwinReplyCategory : null,
      );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Stream<NotificationResponse> get responses => _responses.stream;

  /// Zwalnia port izolatu w tle (koniec pracy aplikacji, testy).
  void dispose() {
    final port = _port;
    if (port == null) return;
    IsolateNameServer.removePortNameMapping(_mainPortName);
    port.close();
    _port = null;
  }

  @override
  Future<List<NotificationResponse>> launchResponses() async {
    // Linux: wtyczka tego nie ma (kliknięcie po zamknięciu aplikacji nigdzie nie trafia).
    final launch = _platform == TargetPlatform.linux
        ? null
        : await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.didNotificationLaunchApp == true
        ? launch?.notificationResponse
        : null;
    return [if (response != null) convert(response), ...await _takePending()];
  }

  /// Odpowiedź wtyczki jako [NotificationResponse].
  @visibleForTesting
  static NotificationResponse convert(fln.NotificationResponse r) =>
      _fromMap(_toMap(r));
}

Map<String, Object?> _toMap(fln.NotificationResponse r) => {
  'payload': r.payload,
  'actionId': r.actionId,
  'input': r.input ?? r.data[replyActionId],
};

/// Ujednolica odpowiedź: Windows podaje akcję w `arguments` (tu: w `payload`).
NotificationResponse _fromMap(Map<Object?, Object?> map) {
  var payload = map['payload'] as String?;
  var actionId = map['actionId'] as String?;
  if (payload != null && payload.startsWith(_windowsReplyPrefix)) {
    payload = payload.substring(_windowsReplyPrefix.length);
    actionId = replyActionId;
  } else if (actionId != replyActionId) {
    actionId = null;
  }
  return NotificationResponse(
    payload: payload,
    actionId: actionId,
    input: map['input'] as String?,
  );
}

Future<List<NotificationResponse>> _takePending() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_pendingKey) ?? const [];
    if (saved.isEmpty) return const [];
    await prefs.remove(_pendingKey);
    final now = DateTime.now();
    return [
      for (final item in saved)
        if (jsonDecode(item) case final Map<String, Object?> map
            when now.difference(
                  DateTime.fromMillisecondsSinceEpoch(map['at'] as int? ?? 0),
                ) <
                _pendingMaxAge)
          _fromMap(map),
    ];
  } on Object catch (error) {
    debugPrint('Powiadomienia: zapisane odpowiedzi (${error.runtimeType})');
    return const [];
  }
}

/// Odpowiedź z powiadomienia obsłużona w izolacie w tle (Android, iOS): przekazuje ją do
/// głównego izolatu, a gdy aplikacja nie działa, zapisuje do wysłania przy następnym starcie.
@pragma('vm:entry-point')
Future<void> notificationBackgroundHandler(fln.NotificationResponse r) async {
  final map = _toMap(r);
  final main = IsolateNameServer.lookupPortByName(_mainPortName);
  if (main != null) {
    main.send(map);
    return;
  }
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getStringList(_pendingKey) ?? const [];
  await prefs.setStringList(_pendingKey, [
    ...saved,
    jsonEncode({...map, 'at': DateTime.now().millisecondsSinceEpoch}),
  ]);
}
