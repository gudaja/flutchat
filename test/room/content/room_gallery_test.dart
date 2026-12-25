import 'dart:async';

import 'package:flutchat/src/media/image_preview.dart';
import 'package:flutchat/src/room/content/image_attachment.dart';
import 'package:flutchat/src/room/content/room_gallery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

GalleryImage _image(String id) {
  final link = '/file-upload/$id/$id.png';
  return GalleryImage(
    title: '$id.png',
    image: AttachmentImage(link: link),
    thumb: null,
    full: null,
    link: link,
  );
}

RoomFile _file(String id) =>
    RoomFile(id: id, name: '$id.png', url: '/file-upload/$id/$id.png');

void main() {
  // Obrazy pokoju od najnowszego: f9 … f0.
  final server = [for (var i = 9; i >= 0; i--) _file('f$i')];
  late List<int> offsets;

  setUp(() => offsets = []);

  RoomGallery gallery(String opened, {List<RoomFile>? files}) {
    final all = files ?? server;
    final g = RoomGallery(
      images: [_image(opened)],
      index: 0,
      pageSize: 3,
      load: (offset, count) async {
        offsets.add(offset);
        return (
          files: all.skip(offset).take(count).toList(),
          total: all.length,
        );
      },
      toImage: (file) => _image(file.id),
    );
    addTearDown(g.dispose);
    return g;
  }

  List<String> titles(RoomGallery g) => [for (final i in g.images) i.title];

  test('znajduje otwarty obraz wśród stron pokoju', () async {
    final g = gallery('f5');
    expect(
      (g.position, g.count, g.canGoBack, g.canGoForward),
      (1, 1, false, false),
    );
    await g.start();
    expect(offsets, [0, 3]);
    expect(titles(g), [for (var i = 4; i <= 9; i++) 'f$i.png']);
    expect(g.current.title, 'f5.png');
    expect((g.position, g.count), (6, 10));
    expect((g.canGoBack, g.canGoForward), (true, true));
  });

  test('strzałka wstecz na początku wczytuje starszą stronę', () async {
    final g = gallery('f3');
    await g.start();
    await g.go(-1);
    expect(g.current.title, 'f2.png');
    expect(offsets, [0, 3, 6]);
    expect(g.position, 3);
    await g.go(-1);
    expect(offsets, [0, 3, 6]);
    await g.go(-1);
    expect(g.current.title, 'f0.png');
    expect(offsets, [0, 3, 6, 9]);
    expect((g.position, g.canGoBack), (1, false));
    await g.go(-1);
    expect(g.current.title, 'f0.png');
  });

  test('strzałka w trakcie szukania: zostaje obraz wybrany strzałką', () async {
    final page = Completer<FilePage>();
    final g = RoomGallery(
      images: [_image('f8'), _image('f9')],
      index: 0,
      load: (_, _) => page.future,
      toImage: (file) => _image(file.id),
    );
    addTearDown(g.dispose);
    final search = g.start();
    await g.go(1);
    expect(g.current.title, 'f9.png');
    page.complete((files: server, total: server.length));
    await search;
    expect(g.current.title, 'f9.png');
    expect((g.position, g.count), (10, 10));
  });

  test('rysunki CAD z grupy obrazów są pomijane', () async {
    RoomFile dwg(String id) =>
        RoomFile(id: id, name: '$id.dwg', type: 'image/vnd.dwg');
    final g = gallery(
      'f9',
      files: [
        _file('f9'),
        dwg('d1'),
        _file('f8'),
        // Cała strona rysunków.
        for (var i = 2; i < 5; i++) dwg('d$i'),
        _file('f7'),
      ],
    );
    await g.start();
    expect(titles(g), ['f8.png', 'f9.png']);
    await g.go(-1);
    expect(g.current.title, 'f8.png');
    await g.go(-1);
    expect(offsets, [0, 3, 6]);
    expect(titles(g), ['f7.png', 'f8.png', 'f9.png']);
    expect(g.current.title, 'f7.png');
    expect((g.position, g.count, g.canGoBack), (1, 3, false));
  });

  test('obrazu nie ma na serwerze: zostają obrazy wiadomości', () async {
    final g = gallery('obcy');
    await g.start();
    expect(titles(g), ['obcy.png']);
    expect(offsets, [0, 3, 6, 9]);
    expect(g.count, 1);
  });

  test('błąd serwera zostawia obrazy wiadomości', () async {
    final g = RoomGallery(
      images: [_image('f1')],
      index: 0,
      load: (_, _) async => throw const RcNetworkException('offline'),
      toImage: (file) => _image(file.id),
    );
    addTearDown(g.dispose);
    await g.start();
    expect(titles(g), ['f1.png']);
    expect(g.loading, isFalse);
  });

  test('id pliku z adresu', () {
    expect(uploadFileId('/file-upload/abc/x.png'), 'abc');
    expect(
      uploadFileId('https://chat.example.com/file-upload/abc/x.png'),
      'abc',
    );
    expect(uploadFileId('https://example.com/x.png'), isNull);
  });
}
