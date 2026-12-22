import 'package:flutchat/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('aplikacja się uruchamia', (tester) async {
    await tester.pumpWidget(const FlutchatApp());
    expect(find.text('flutchat'), findsOneWidget);
  });
}
