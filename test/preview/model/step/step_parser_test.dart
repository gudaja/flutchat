// Czytnik składni STEP (ISO 10303-21), próba MED-21 (f55).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/preview/model/step/step_parser.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _file(String data, {bool end = true}) => Uint8List.fromList(
  utf8.encode(
    'ISO-10303-21;\nHEADER;\nFILE_SCHEMA((\'AUTOMOTIVE_DESIGN\'));\nENDSEC;\n'
    'DATA;\n$data\n${end ? 'ENDSEC;\nEND-ISO-10303-21;\n' : ''}',
  ),
);

Uint8List _latin1File(List<int> data) => Uint8List.fromList([
  ...ascii.encode('ISO-10303-21;\nHEADER;\nENDSEC;\nDATA;\n'),
  ...data,
  ...ascii.encode('\nENDSEC;\nEND-ISO-10303-21;\n'),
]);

String _name(StepFile f, int id) => f.entity(id)!.params[0]! as String;

void main() {
  test('encje proste i złożone, parametry wszystkich rodzajów', () {
    final f = StepFile.parse(
      _file('''
#1=CARTESIAN_POINT('p',(0.,1.5,-2.E-3));
#2 = ( LENGTH_UNIT() NAMED_UNIT(*) SI_UNIT(.MILLI.,.METRE.) );
#3=MEASURE(LENGTH_MEASURE(25.4),#1,\$,"0F",(1,2,3),((1.,2.),(3.,4.)));
/* komentarz; ze średnikiem */
#10=B_SPLINE(3,(#1,#2),.T.);
'''),
    );
    expect(f.schemas, ['AUTOMOTIVE_DESIGN']);
    expect(f.count, 4);
    expect(f.truncated, isFalse);
    final p = f.entity(1)!;
    expect(p.type, 'CARTESIAN_POINT');
    expect(p.params[1], isA<Float64List>());
    expect(p.params[1], [0.0, 1.5, -0.002]);
    final unit = f.entity(2)!;
    expect(unit.type, '');
    expect(unit.types, ['LENGTH_UNIT', 'NAMED_UNIT', 'SI_UNIT']);
    expect(unit.part('SI_UNIT')!.params, [
      const StepEnum('MILLI'),
      const StepEnum('METRE'),
    ]);
    expect(unit.part('NAMED_UNIT')!.params.single, StepDerived.instance);
    expect(f.typesAt(f.indexOf(2)), ['LENGTH_UNIT', 'NAMED_UNIT', 'SI_UNIT']);
    final m = f.entity(3)!;
    expect((m.params[0]! as StepTyped).type, 'LENGTH_MEASURE');
    expect((m.params[0]! as StepTyped).value, 25.4);
    expect(m.params[1], const StepRef(1));
    expect(m.params[2], isNull);
    expect((m.params[3]! as StepBinary).hex, '0F');
    final rows = m.params[5]! as StepRows;
    expect(rows.width, 2);
    expect(rows[1], [3.0, 4.0]);
    // Lista mieszana zaczynająca się od liczby całkowitej zachowuje int.
    final spline = f.entity(10)!;
    expect(spline.params[0], isA<int>());
    expect(spline.params[1], [const StepRef(1), const StepRef(2)]);
  });

  test('liczby: wykładniki, dużo cyfr, bez cyfry po kropce', () {
    final f = StepFile.parse(
      _file(
        '#1=X((1.,-0.5E-2,1.E3,0.70710678118654757,123456789012345678.,'
        '1.5E300,-0.,7));',
      ),
    );
    final v = f.entity(1)!.params[0]! as Float64List;
    expect(v[0], 1.0);
    expect(v[1], -0.005);
    expect(v[2], 1000.0);
    expect(v[3], 0.70710678118654757);
    expect(v[4], 123456789012345678.0);
    expect(v[5], 1.5e300);
    expect(v[6], 0.0);
    expect(v[7], 7.0);
  });

  test(
    'napisy: apostrofy, \\X\\, \\X2\\, \\X4\\, \\S\\ ze stroną, końce wierszy',
    () {
      final f = StepFile.parse(
        _file(r'''
#1=N('it''s');
#2=N('caf\X\E9');
#3=N('\X2\00710105017C\X0\');
#4=N('\X4\0001F600\X0\!');
#5=N('\PB\\S\1');
#6=N('dwa
wiersze');
#7=N('ukośnik \\ i zły \X2\00ZZ\X0\');
#8=N('\X2\D83DDE00\X0\');
'''),
      );
      expect(_name(f, 1), "it's");
      expect(_name(f, 2), 'café');
      expect(_name(f, 3), 'qąż');
      expect(_name(f, 4), '😀!');
      // \S\1 to bajt 0xB1, w ISO 8859-2 litera ą.
      expect(_name(f, 5), 'ą');
      expect(_name(f, 6), 'dwawiersze');
      expect(_name(f, 7), startsWith(r'ukośnik \ i zły '));
      expect(_name(f, 7), contains('\uFFFD'));
      expect(_name(f, 8), '😀');
    },
  );

  test('surowe bajty: UTF-8, a gdy to nie UTF-8, Latin-1', () {
    final utf = StepFile.parse(_file("#1=N('żółw');"));
    expect(_name(utf, 1), 'żółw');
    final latin = StepFile.parse(
      _latin1File([...ascii.encode("#1=N('caf"), 0xE9, ...ascii.encode("');")]),
    );
    expect(_name(latin, 1), 'café');
  });

  test('plik obcięty w środku rekordu i w środku napisu', () {
    const full = "#1=A('x');\n#2=B((1.,2.,3.));\n#3=C('niedokończony";
    final f = StepFile.parse(_file(full, end: false));
    expect(f.truncated, isTrue);
    expect(f.count, 2);
    expect(f.entity(2)!.params[0], [1.0, 2.0, 3.0]);
    expect(f.entity(3), isNull);
    // Bez END-ISO, ale z pełnymi rekordami.
    final g = StepFile.parse(_file('#1=A(1);', end: false));
    expect(g.truncated, isTrue);
    expect(g.count, 1);
  });

  test('rekordy uszkodzone i powtórzone numery nie psują reszty', () {
    final f = StepFile.parse(
      _file('''
#1=A((1,2);
#2=B(1,2);
#2=C(3);
#x=D(4);
#3=E(.T);
#4=F(5);
'''),
    );
    expect(f.malformed, 2); // drugi #2 i #x
    expect(f.entity(1), isNull);
    expect(f.entity(2)!.type, 'B');
    expect(f.entity(3), isNull);
    expect(f.entity(4)!.params, [5]);
    expect(f.malformed, 4);
  });

  test('głębokie zagnieżdżenie nie przepełnia stosu', () {
    final deep = '${'(' * 100000}1${')' * 100000}';
    final f = StepFile.parse(
      _file('#1=A($deep);\n#2=B(${'(' * 60}1${')' * 60});'),
    );
    expect(f.entity(1), isNull);
    expect(f.entity(2), isNotNull);
  });

  test('cykl odwołań: czytnik składni nie idzie za odwołaniami', () {
    final f = StepFile.parse(_file('#1=A(#2);\n#2=A(#1);\n#3=A(#3);'));
    expect(f.entity(1)!.params[0], const StepRef(2));
    expect(f.entity(3)!.params[0], const StepRef(3));
  });

  test('długa lista współrzędnych idzie do jednej płaskiej tablicy', () {
    const n = 200000;
    final sb = StringBuffer("#1=COORDINATES_LIST('',$n,(");
    for (var i = 0; i < n; i++) {
      if (i > 0) sb.write(',');
      sb.write('($i.,0.5,-1.)');
    }
    sb.write('));');
    final f = StepFile.parse(_file(sb.toString()));
    final rows = f.entity(1)!.params[2]! as StepRows;
    expect(rows.length, n);
    expect(rows.flat.length, 3 * n);
    expect(rows[n - 1], [n - 1.0, 0.5, -1.0]);
  });

  test('indeks rośnie z liczbą encji, numery rzadkie i duże', () {
    final sb = StringBuffer();
    for (var i = 0; i < 5000; i++) {
      sb.writeln('#${i * 7919 + 100000}=P($i);');
    }
    final f = StepFile.parse(_file(sb.toString()));
    expect(f.count, 5000);
    expect(f.entity(4999 * 7919 + 100000)!.params, [4999]);
    expect(f.entity(5), isNull);
  });
}
