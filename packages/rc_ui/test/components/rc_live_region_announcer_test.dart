import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Obszar na żywo z tekstem i zwykły tekst obok, zmieniane z zewnątrz.
class _Host extends StatefulWidget {
  const _Host({required this.enabled});

  final bool enabled;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  String live = '';
  String plain = 'Zwykły tekst';
  bool hidden = false;

  void set({String? live, String? plain, bool? hidden}) => setState(() {
    this.live = live ?? this.live;
    this.plain = plain ?? this.plain;
    this.hidden = hidden ?? this.hidden;
  });

  @override
  Widget build(BuildContext context) => RcLiveRegionAnnouncer(
    enabled: widget.enabled,
    child: Column(
      children: [
        Text(plain),
        ExcludeSemantics(
          excluding: hidden,
          child: Semantics(
            liveRegion: true,
            container: true,
            child: live.isEmpty ? const SizedBox.shrink() : Text(live),
          ),
        ),
      ],
    ),
  );
}

Future<_HostState> _pump(
  WidgetTester tester, {
  bool enabled = true,
  String live = '',
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildThemeData(RcThemes.light()),
      home: Scaffold(body: _Host(enabled: enabled)),
    ),
  );
  final state = tester.state<_HostState>(find.byType(_Host));
  if (live.isNotEmpty) {
    state.set(live: live);
    await tester.pump();
  }
  // Dołączenie do drzewa semantyki w klatce po pierwszej.
  await tester.pump();
  return state;
}

List<String> _messages(WidgetTester tester) => [
  for (final a in tester.takeAnnouncements()) a.message,
];

void main() {
  testWidgets('zmiana obszaru na żywo jest ogłaszana raz (A11Y-01)', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final host = await _pump(tester);
    expect(_messages(tester), isEmpty);

    host.set(live: 'Brak połączenia z serwerem');
    await tester.pump();
    expect(_messages(tester), ['Brak połączenia z serwerem']);

    // Ta sama treść po przebudowie: bez powtórki.
    host.set(plain: 'Inny zwykły tekst');
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(_messages(tester), isEmpty);
    semantics.dispose();
  });

  testWidgets(
    'szybkie zmiany łączą się w jedno ogłoszenie z ostatnią treścią',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await _pump(tester);

      host.set(live: 'Wysyłanie 10%');
      await tester.pump();
      expect(_messages(tester), ['Wysyłanie 10%']);

      for (final p in [20, 30, 40, 50]) {
        host.set(live: 'Wysyłanie $p%');
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_messages(tester), isEmpty);
      await tester.pump(const Duration(seconds: 1));
      expect(_messages(tester), ['Wysyłanie 50%']);

      // Po odstępie bez zmian: nic więcej.
      await tester.pump(const Duration(seconds: 2));
      expect(_messages(tester), isEmpty);
      semantics.dispose();
    },
  );

  testWidgets(
    'obszar widoczny od początku, ukryty i zwykły tekst bez ogłoszeń',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final host = await _pump(tester, live: 'Na starcie');
      tester.takeAnnouncements();

      host.set(plain: 'Nowy zwykły tekst');
      await tester.pump();
      expect(_messages(tester), isEmpty);

      host.set(hidden: true);
      await tester.pump();
      host.set(live: 'Ukryty komunikat');
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(_messages(tester), isEmpty);
      semantics.dispose();
    },
  );

  testWidgets('obszar rozlany na ekran z polem i nagłówkiem nie jest czytany', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final text = ValueNotifier('Pierwsza');
    addTearDown(text.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildThemeData(RcThemes.light()),
        home: Scaffold(
          body: RcLiveRegionAnnouncer(
            enabled: true,
            // Bez `container`: flaga trafia na węzeł z nagłówkiem i polem.
            child: Semantics(
              liveRegion: true,
              child: Column(
                children: [
                  Semantics(header: true, child: const Text('Pokój')),
                  const TextField(),
                  ValueListenableBuilder(
                    valueListenable: text,
                    builder: (context, value, _) => Text(value),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    text.value = 'Druga';
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(_messages(tester), isEmpty);
    semantics.dispose();
  });

  testWidgets('wyłączony nic nie ogłasza', (tester) async {
    final semantics = tester.ensureSemantics();
    final host = await _pump(tester, enabled: false);
    host.set(live: 'Błąd');
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(_messages(tester), isEmpty);
    semantics.dispose();
  });

  testWidgets('domyślnie działa tylko na Linuksie', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(RcLiveRegionAnnouncer.platformNeedsIt, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(RcLiveRegionAnnouncer.platformNeedsIt, isFalse);
    debugDefaultTargetPlatformOverride = null;
  });
}
