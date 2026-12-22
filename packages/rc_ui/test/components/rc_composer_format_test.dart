import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

/// Tekst z zaznaczeniem zapisanym w nawiasach klamrowych: `a{bc}d` to
/// zaznaczone „bc”, `ab{}c` to kursor po „ab”. Bez klamer: koniec tekstu
/// i zaznaczenie nieprawidłowe.
TextEditingValue v(String marked) {
  final start = marked.indexOf('{');
  if (start == -1) {
    return TextEditingValue(text: marked);
  }
  final end = marked.indexOf('}') - 1;
  return TextEditingValue(
    text: marked.replaceFirst('{', '').replaceFirst('}', ''),
    selection: TextSelection(baseOffset: start, extentOffset: end),
  );
}

/// Odwrotność [v]: tekst z zaznaczeniem w klamrach.
String marked(TextEditingValue value) {
  final s = value.selection;
  return value.text
      .replaceRange(s.end, s.end, '}')
      .replaceRange(s.start, s.start, '{');
}

void main() {
  // (format, przed, po): składnia z client/lib/messageBoxFormatting.ts.
  const cases = <(RcFormat, String, String)>[
    // Pogrubienie: zaznaczenie zostaje na tym samym tekście.
    (RcFormat.bold, 'a {bc} d', 'a *{bc}* d'),
    (RcFormat.bold, 'ab{}', 'ab*{}*'),
    (RcFormat.bold, '', '*{}*'),
    // Przełączanie: znaczniki wokół zaznaczenia albo w nim.
    (RcFormat.bold, 'a *{bc}* d', 'a {bc} d'),
    (RcFormat.bold, 'a {*bc*} d', 'a {bc} d'),
    (RcFormat.bold, '*{}*', '{}'),
    (RcFormat.italic, '{tekst}', '_{tekst}_'),
    (RcFormat.italic, '_{tekst}_', '{tekst}'),
    (RcFormat.strike, 'x {y}', 'x ~{y}~'),
    (RcFormat.strike, 'x ~{y}~', 'x {y}'),
    (RcFormat.inlineCode, '{kod}', '`{kod}`'),
    (RcFormat.inlineCode, '`{kod}`', '{kod}'),
    // Różne znaczniki się nie znoszą: kursywa wewnątrz pogrubienia.
    (RcFormat.italic, '*{a}*', '*_{a}_*'),
    (RcFormat.codeBlock, '{x = 1}', '```\n{x = 1}\n```'),
    (RcFormat.codeBlock, '```\n{x = 1}\n```', '{x = 1}'),
    (RcFormat.codeBlock, '{}', '```\n{}\n```'),
    // Link: kursor w nawiasie na adres, bez zaznaczenia w nawiasie na tekst.
    (RcFormat.link, 'zobacz {to}', 'zobacz [to]({})'),
    (RcFormat.link, 'ab{}', 'ab[{}]()'),
    (RcFormat.link, 'a {[to](http://x)} b', 'a {to} b'),
    // Lista punktowana: każda linia bloku, puste linie zostają.
    (RcFormat.bulletedList, '{}', '- {}'),
    (RcFormat.bulletedList, 'raz{}', '- raz{}'),
    (RcFormat.bulletedList, 'r{a}z', '- r{a}z'),
    (RcFormat.bulletedList, '{raz\n\ndwa}', '{- raz\n\n- dwa}'),
    (RcFormat.bulletedList, 'r{az\ndw}a\ntrzy', '- r{az\n- dw}a\ntrzy'),
    (RcFormat.bulletedList, '- {raz\n- dwa}', '{raz\ndwa}'),
    (RcFormat.bulletedList, '* raz{}', 'raz{}'),
    (RcFormat.bulletedList, '- {}raz', '{}raz'),
    // Zmiana rodzaju listy zastępuje znacznik.
    (RcFormat.bulletedList, '{1. raz\n2. dwa}', '{- raz\n- dwa}'),
    // Pole zadania nie jest punktem listy.
    (RcFormat.bulletedList, '- [ ] zadanie{}', '- - [ ] zadanie{}'),
    (RcFormat.numberedList, '{raz\ndwa\ntrzy}', '{1. raz\n2. dwa\n3. trzy}'),
    (RcFormat.numberedList, '{raz\n\ndwa}', '{1. raz\n\n2. dwa}'),
    (RcFormat.numberedList, '{1. raz\n2. dwa}', '{raz\ndwa}'),
    (RcFormat.numberedList, '{- raz\n- dwa}', '{1. raz\n2. dwa}'),
    (RcFormat.numberedList, 'wstęp\nraz{}', 'wstęp\n1. raz{}'),
  ];

  for (final (format, before, after) in cases) {
    test('${format.name}: ${before.replaceAll('\n', r'\n')}', () {
      expect(marked(rcApplyFormat(v(before), format)), after);
    });
  }

  test('bez zaznaczenia formatuje na końcu tekstu', () {
    expect(marked(rcApplyFormat(v('abc'), RcFormat.bold)), 'abc*{}*');
  });

  test('podwójne użycie wraca do tekstu wejściowego', () {
    for (final format in RcFormat.values.where((f) => f != RcFormat.link)) {
      final start = v('raz {dwa} trzy');
      final twice = rcApplyFormat(rcApplyFormat(start, format), format);
      expect(twice.text, start.text, reason: format.name);
    }
  });

  test('składanie znaków (IME) nie przechodzi do wyniku', () {
    const value = TextEditingValue(
      text: 'ab',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange(start: 0, end: 2),
    );
    expect(rcApplyFormat(value, RcFormat.bold).composing, TextRange.empty);
  });
}
