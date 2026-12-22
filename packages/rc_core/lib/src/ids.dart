import 'dart:math';

const _alphabet = '23456789ABCDEFGHJKLMNPQRSTWXYZabcdefghijkmnopqrstuvwxyz';
final _random = Random.secure();

/// Losowe id w formacie Rocket.Chat (17 znaków), np. dla wysyłanej wiadomości.
String newRcId() => List.generate(
  17,
  (_) => _alphabet[_random.nextInt(_alphabet.length)],
).join();
