import 'package:flutchat/src/rooms/room_list_avatars.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_ui/rc_ui.dart';

import '../helpers/fakes.dart';

void main() {
  test('awatar pokoju: PNG z rozmiarem, etagiem i tokenem w zapytaniu', () {
    final avatars = RoomListAvatars(testSession());

    final image =
        avatars.room('r1', size: 56, etag: 'e1') as CachedNetworkImageProvider;

    final url = Uri.parse(image.url);
    expect(url.path, '/avatar/room/r1');
    expect(url.queryParameters, {
      'format': 'png',
      'size': '56',
      'etag': 'e1',
      'rc_uid': 'uAbC123',
      'rc_token': 'tajny-token',
    });
    expect(image.cacheKey, isNot(contains('tajny-token')));
    expect(image.cacheKey, isNot(contains('rc_uid')));
  });

  test('awatar użytkownika pod podkatalogiem serwera, nazwa zakodowana', () {
    final avatars = RoomListAvatars(
      testSession(baseUrl: Uri.parse('https://example.com/czat/')),
    );

    final image =
        avatars.user('jan kowalski', size: 28) as CachedNetworkImageProvider;

    final url = Uri.parse(image.url);
    expect(url.pathSegments, ['czat', 'avatar', 'jan kowalski']);
    expect(url.queryParameters, isNot(contains('etag')));
  });

  test('ten sam obraz po nowym logowaniu (inny token)', () {
    final before = RoomListAvatars(testSession()).user('anna', size: 28);
    final after = RoomListAvatars(testSession(token: 'nowy'))
        .user('anna', size: 28);

    expect(after, before);
  });
}
