import 'dart:async';

import 'package:flutchat/src/media/media_source.dart';
import 'package:flutchat/src/media/upload_manager.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Wysyłki plików jednego pokoju (albo wątku) dla ekranu: lista [UploadTask] w kolejności
/// dodania. Same wysyłki należą do [UploadManager] konta: zamknięcie cubitu (wyjście z pokoju)
/// ich nie przerywa, a nowy cubit tego pokoju od razu je widzi.
///
/// Bez [threadId] widać wysyłki na oś pokoju, z [threadId] tylko wysyłki do tego wątku.
class UploadsCubit extends Cubit<List<UploadTask>> {
  UploadsCubit(this._manager, this.rid, {this.threadId, this.direct = false})
    : super(const []) {
    _subscription = _manager.watch(rid).listen((tasks) {
      emit([
        for (final task in tasks)
          if (task.threadId == threadId) task,
      ]);
    });
  }

  final UploadManager _manager;
  final String rid;
  final String? threadId;

  /// Rozmowa bezpośrednia (zasada `FileUpload_Enabled_Direct`).
  final bool direct;
  late final StreamSubscription<List<UploadTask>> _subscription;

  /// Dodaje pliki do kolejki. [text] i [description] dostaje tylko pierwszy plik przyjęty przez
  /// zasady serwera (tak jak w oryginale opis dotyczy jednego pliku; tekst przy odrzuconym by
  /// przepadł). Zwraca zadania; odrzucone przez zasady serwera mają [UploadPhase.rejected]
  /// i [UploadTask.rejection].
  List<UploadTask> add(
    List<MediaSource> sources, {
    String? text,
    String? description,
  }) {
    final tasks = <UploadTask>[];
    var withText = true;
    for (final source in sources) {
      final task = _manager.add(
        rid,
        source,
        threadId: threadId,
        text: withText ? text : null,
        description: withText ? description : null,
        direct: direct,
      );
      if (task.phase != UploadPhase.rejected) withText = false;
      tasks.add(task);
    }
    return tasks;
  }

  bool retry(String id) => _manager.retry(id);

  bool cancel(String id) => _manager.cancel(id);

  /// Świadome wysłanie pliku, z którego nie dało się usunąć położenia.
  bool sendWithLocation(String id) => _manager.sendWithLocation(id);

  bool dismiss(String id) => _manager.dismiss(id);

  /// Usuwa z listy wszystkie zakończone (wysłane, odrzucone, przerwane).
  void dismissFinished() {
    for (final task in state) {
      if (task.phase == UploadPhase.done ||
          task.phase == UploadPhase.rejected ||
          task.phase == UploadPhase.cancelled) {
        _manager.dismiss(task.id);
      }
    }
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
