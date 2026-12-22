import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

// Przykład nie ma własnego pubspec, więc nie da się go zaimportować przez package:.
// ignore: avoid_relative_lib_imports
import '../../example/lib/message_demo.dart';
import 'support.dart';

void main() {
  for (final id in [...RcThemes.ids, 'canary']) {
    testWidgets('strona przykładu z treścią wiadomości: $id', (tester) async {
      useView(tester, size: const Size(1000, 1400));
      await tester.pumpWidget(
        messageApp(const MessageDemo(), theme: RcThemes.byId(id), width: 360),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(RcMessageBody), findsOneWidget);
      await tester.tapOnText(find.textRange.ofSubstring('https://flutter.dev'));
      await tester.pump();
      expect(
        find.text('Ostatnia akcja: link: https://flutter.dev'),
        findsOneWidget,
      );
    });
  }
}
