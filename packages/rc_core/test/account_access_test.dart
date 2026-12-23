import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

void main() {
  group('RegistrationSettings', () {
    test('tryby i pola z ustawień publicznych', () {
      final settings = RegistrationSettings.of(
        const ServerSettings({
          'Accounts_RegistrationForm': 'Secret URL',
          'Accounts_RequireNameForSignUp': false,
          'Accounts_ManuallyApproveNewUsers': true,
          'Accounts_CustomFields':
              '{"rola":{"type":"select","options":["a","b"],"required":true,'
              '"defaultValue":"a"},"miasto":{"type":"text","minLength":2,"maxLength":5}}',
          'Accounts_RegistrationForm_LinkReplacementText': 'Zamknięte',
          'Accounts_PasswordReset': false,
        }),
      );
      expect(settings.mode, RegistrationMode.secretUrl);
      expect(settings.requireName, isFalse);
      expect(settings.requirePasswordConfirmation, isTrue);
      expect(settings.manualApproval, isTrue);
      expect(settings.passwordReset, isFalse);
      expect(settings.disabledText, 'Zamknięte');
      expect(settings.customFields.map((f) => f.name), ['rola', 'miasto']);
      expect(settings.customFields.first.defaultValue, 'a');
    });

    test('nieznany tryb to wyłączona rejestracja', () {
      expect(RegistrationMode.parse('Public'), RegistrationMode.public);
      expect(RegistrationMode.parse('Disabled'), RegistrationMode.disabled);
      expect(RegistrationMode.parse('coś'), RegistrationMode.disabled);
      expect(RegistrationMode.parse(null), RegistrationMode.disabled);
    });
  });

  group('CustomFieldDefinition', () {
    test('pusty albo zły JSON: brak pól', () {
      expect(CustomFieldDefinition.parse(''), isEmpty);
      expect(CustomFieldDefinition.parse('{zły'), isEmpty);
      expect(CustomFieldDefinition.parse('[1]'), isEmpty);
    });

    test('etykieta z ustawienia, jak web: label albo nazwa', () {
      final fields = CustomFieldDefinition.parse(
        '{"dzial": {"type": "text", "label": "Dział firmy"},'
        ' "kod": {"type": "text", "label": "  "}, "tel": {"type": "text"}}',
      );
      expect(fields.map((f) => f.label), ['Dział firmy', null, null]);
      expect(fields.map((f) => f.title), ['Dział firmy', 'kod', 'tel']);
      expect(fields.first, isNot(const CustomFieldDefinition(name: 'dzial')));
    });

    group('CustomFieldRejection: tekst serwera (validateCustomFields.js)', () {
      final fields = CustomFieldDefinition.parse(
        '{"dzial": {"type": "select", "options": ["IT"]},'
        ' "lista ze spacją": {"type": "text"}, "kod": {"type": "text"}}',
      );
      for (final (reason, field, error, limit) in [
        ('Field dzial is required', 'dzial', CustomFieldError.required, null),
        (
          'Value for field dzial is invalid',
          'dzial',
          CustomFieldError.notAnOption,
          null,
        ),
        (
          'Max length of field lista ze spacją 5',
          'lista ze spacją',
          CustomFieldError.tooLong,
          5,
        ),
        ('Min length of field kod 3', 'kod', CustomFieldError.tooShort, 3),
      ]) {
        test(reason, () {
          final rejection = CustomFieldRejection.parse(reason, fields)!;
          expect(rejection.field.name, field);
          expect(rejection.error, error);
          expect(rejection.limit, limit);
        });
      }

      test('nieznane pole albo inny tekst: null', () {
        expect(
          CustomFieldRejection.parse('Field inne is required', fields),
          isNull,
        );
        expect(CustomFieldRejection.parse('Invalid JSON', fields), isNull);
        expect(CustomFieldRejection.parse(null, fields), isNull);
      });
    });

    test('sprawdzanie jak validateCustomFields', () {
      const select = CustomFieldDefinition(
        name: 'rola',
        type: CustomFieldType.select,
        required: true,
        options: ['a', 'b'],
      );
      expect(select.validate(''), CustomFieldError.required);
      expect(select.validate('c'), CustomFieldError.notAnOption);
      expect(select.validate('a'), isNull);

      const text = CustomFieldDefinition(
        name: 'miasto',
        minLength: 2,
        maxLength: 5,
      );
      expect(text.validate(''), isNull, reason: 'puste i nieobowiązkowe');
      expect(text.validate('a'), CustomFieldError.tooShort);
      expect(text.validate('abcdef'), CustomFieldError.tooLong);
      expect(text.validate(' abc '), isNull);
    });
  });

  test('RegistrationRequest: pole pass, sekret i powód tylko gdy są', () {
    const request = RegistrationRequest(
      username: 'nowy',
      name: '',
      email: 'n@example.com',
      password: 'Tajne-haslo-1234',
      reason: '  ',
      customFields: {'rola': 'a'},
    );
    expect(request.toJson(), {
      'username': 'nowy',
      'name': '',
      'email': 'n@example.com',
      'pass': 'Tajne-haslo-1234',
      'customFields': {'rola': 'a'},
    });
    expect(request.toString(), isNot(contains('Tajne')));
    expect(
      const RegistrationRequest(
        username: 'u',
        name: 'n',
        email: 'e',
        password: 'p',
        secret: 'abc',
        reason: ' bo tak ',
      ).toJson(),
      containsPair('secret', 'abc'),
    );
  });

  test('RegisteredUser: konto czekające na zatwierdzenie', () {
    expect(
      RegisteredUser.fromJson(const {
        '_id': 'u1',
        'username': 'n',
        'active': false,
      }),
      const RegisteredUser(id: 'u1', username: 'n', active: false),
    );
    expect(RegisteredUser.fromJson(const {'_id': 'u1'}).active, isTrue);
  });

  test('Invite i InviteRoom z odpowiedzi serwera', () {
    final invite = Invite.fromJson(const {
      '_id': 'deGgFe',
      'days': 1,
      'maxUses': 0,
      'rid': 'r1',
      'userId': 'u1',
      'createdAt': '2026-12-23T01:08:59.094Z',
      'expires': '2026-12-24T01:08:59.094Z',
      'url': 'https://go.rocket.chat/invite?host=chat.example.com&path=invite%2FdeGgFe',
      'uses': 0,
    });
    expect(invite.id, 'deGgFe');
    expect(invite.expires, DateTime.utc(2026, 12, 24, 1, 8, 59, 94));
    // Identyfikator zaproszenia to jego token: nie trafia do logów.
    expect(invite.toString(), isNot(contains('deGgFe')));
    expect(
      Invite.fromJson(const {'_id': 'x', 'rid': 'r', 'expires': null}).expires,
      isNull,
    );

    expect(
      InviteRoom.fromJson(const {
        'rid': 'r1',
        't': 'p',
        'name': 'g',
        'fname': 'G',
      }),
      const InviteRoom(
        rid: 'r1',
        type: RoomType.privateGroup,
        name: 'g',
        friendlyName: 'G',
      ),
    );
  });

  test('isValidEmail: jedna małpa, bez spacji w środku', () {
    expect(isValidEmail('a@b'), isTrue);
    expect(isValidEmail(' a.b@example.com '), isTrue);
    expect(isValidEmail('a@@b'), isFalse);
    expect(isValidEmail('ab'), isFalse);
    expect(isValidEmail('@b'), isFalse);
    expect(isValidEmail('a b@c'), isFalse);
  });
}
