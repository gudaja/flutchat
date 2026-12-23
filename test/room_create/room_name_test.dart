import 'package:flutchat/src/room_create/room_name.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

void main() {
  final cases =
      <
        ({
          String name,
          Map<String, Object?> settings,
          RoomNameProblem? expected,
        })
      >[
        (name: '', settings: {}, expected: RoomNameProblem.empty),
        (name: '   ', settings: {}, expected: RoomNameProblem.empty),
        (name: 'zespol-1_a.b', settings: {}, expected: null),
        (name: '  zespol  ', settings: {}, expected: null),
        (name: 'zła nazwa', settings: {}, expected: RoomNameProblem.invalid),
        (name: 'zespół', settings: {}, expected: RoomNameProblem.invalid),
        (
          name: 'zespół',
          settings: {'UI_Allow_room_names_with_special_chars': true},
          expected: null,
        ),
        (
          name: 'abc',
          settings: {'UTF8_Channel_Names_Validation': '[a-z]{2}'},
          expected: RoomNameProblem.invalid,
        ),
        (
          name: 'ab',
          settings: {'UTF8_Channel_Names_Validation': '[a-z]{2}'},
          expected: null,
        ),
        (
          name: 'zespół',
          settings: {'UTF8_Channel_Names_Validation': r'[\p{L}0-9-]+'},
          // Bez flagi unicode, jak RegExp serwera bez `u`: \p{L} nie znaczy „litera”.
          expected: RoomNameProblem.invalid,
        ),
        (
          name: 'dobra',
          settings: {'UTF8_Channel_Names_Validation': '[a-z'},
          expected: null,
        ),
        (
          name: 'zła!',
          settings: {'UTF8_Channel_Names_Validation': '[a-z'},
          expected: RoomNameProblem.invalid,
        ),
      ];
  for (final c in cases) {
    test('"${c.name}" przy ${c.settings}', () {
      expect(checkRoomName(c.name, ServerSettings(c.settings)), c.expected);
    });
  }
}
