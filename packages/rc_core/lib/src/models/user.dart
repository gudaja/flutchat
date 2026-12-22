import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:rc_core/src/json.dart';

part 'user.freezed.dart';
part 'user.g.dart';

/// Obecność użytkownika. Kolejność odpowiada kodom 0..3 ze strumienia `stream-user-presence`.
enum UserPresence { offline, online, away, busy }

/// Skrócony opis użytkownika dołączany do wiadomości i pokoi.
@freezed
abstract class UserRef with _$UserRef {
  const factory UserRef({
    @JsonKey(name: '_id') required String id,
    String? username,
    String? name,
  }) = _UserRef;

  const UserRef._();

  factory UserRef.fromJson(Json json) => _$UserRefFromJson(json);

  /// Nazwa do pokazania zgodnie z ustawieniem serwera `UI_Use_Real_Name`.
  String displayName({required bool useRealName}) =>
      (useRealName ? name ?? username : username ?? name) ?? id;
}

/// Zalogowany użytkownik (`me`).
@freezed
abstract class Me with _$Me {
  @RcDateConverter()
  const factory Me({
    @JsonKey(name: '_id') required String id,
    required String username,
    String? name,
    String? email,
    @Default(UserPresence.offline)
    @JsonKey(unknownEnumValue: UserPresence.offline)
    UserPresence status,
    String? statusText,
    @Default(<String>[]) List<String> roles,
    String? avatarETag,

    /// Ustawienia użytkownika; preferencje są pod kluczem `preferences`.
    @Default(<String, Object?>{}) Json settings,
  }) = _Me;

  const Me._();

  factory Me.fromJson(Json json) => _$MeFromJson(json);

  Json get preferences => switch (settings['preferences']) {
    final Json value => value,
    _ => const {},
  };
}
