import 'dart:async';

import 'package:flutchat/src/room_info/room_files_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';

import '../helpers/room_admin_fakes.dart';

void main() {
  late FakeRoomOperations ops;

  setUp(() {
    ops = FakeRoomOperations()
      ..fileLists['r1'] = [
        const RoomFile(id: 'f1', name: 'zdjecie.png', type: 'image/png'),
        const RoomFile(id: 'f2', name: 'raport.pdf', type: 'application/pdf'),
        const RoomFile(id: 'f3', name: 'wykres.png', type: 'image/png'),
        const RoomFile(id: 'f4', name: 'notatka.txt', type: 'text/plain'),
      ];
  });

  RoomFilesCubit cubit() {
    final created = RoomFilesCubit(
      rid: 'r1',
      operations: ops,
      pageSize: 2,
      searchDelay: const Duration(milliseconds: 10),
    );
    addTearDown(created.close);
    return created;
  }

  List<String> ids(RoomFilesCubit c) => [for (final f in c.state.files) f.id];

  test('strony, rodzaj od razu, nazwa z opóźnieniem', () async {
    final files = cubit();
    await files.load();
    expect(ids(files), ['f1', 'f2']);
    expect(files.state.hasMore, isTrue);
    await files.loadMore();
    expect(ids(files), ['f1', 'f2', 'f3', 'f4']);
    expect(files.state.hasMore, isFalse);

    await files.setType(RoomFileType.image);
    expect(ids(files), ['f1', 'f3']);
    expect(files.state.total, 2);

    files.setName('wyk');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(ids(files), ['f3']);
    expect(ops.calls.last, 'files r1 image wyk 0');
  });

  test('wyścig: odpowiedź dla starego rodzaju jest odrzucana', () async {
    final slow = Completer<void>();
    ops.queuedGates['files'] = [slow];
    final files = cubit();
    final first = files.load();
    await pumpEventQueue();
    await files.setType(RoomFileType.text);
    expect(ids(files), ['f4']);
    slow.complete();
    await first;
    expect(ids(files), ['f4']);
    expect(files.state.type, RoomFileType.text);
  });

  test('kolejna strona w trakcie opóźnienia nazwy nic nie dopisuje', () async {
    final files = cubit();
    await files.load();
    files.setName('png');
    await files.loadMore();
    expect(ids(files), ['f1', 'f2']);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(ids(files), ['f1', 'f3']);
    expect(ops.calls.where((c) => c.startsWith('files')), hasLength(2));
  });

  test('błąd: failed i ponowienie', () async {
    ops.errors['files'] = const RcForbiddenException('nie');
    final files = cubit();
    await files.load();
    expect(files.state.status, PagedStatus.failed);
    expect(files.state.failure?.kind.name, 'forbidden');
    await files.load();
    expect(files.state.status, PagedStatus.ready);
  });
}
