import 'dart:async';
import 'dart:isolate';

import 'package:flutchat/src/preview/model/model_engine.dart';
import 'package:flutchat/src/preview/model/model_mesh.dart';
import 'package:flutchat/src/preview/model/model_reader.dart';
import 'package:flutter/foundation.dart';

/// Komputery i telefony: model żyje w osobnym wątku, interfejs dostaje gotowe obrazy.
ModelEngine createPlatformModelEngine() => IsolateModelEngine();

/// Silnik w osobnym izolacie. Siatka nie przechodzi między wątkami: izolat dostaje bajty
/// pliku, czyta je, trzyma scenę i oddaje obrazy klatek bez kopiowania
/// (`TransferableTypedData`). [dispose] zabija izolat, więc pamięć modelu wraca od razu.
final class IsolateModelEngine implements ModelEngine {
  IsolateModelEngine({
    this.limits = modelLimits,
    this.motionTriangles = motionTriangleLimit,
  });

  final ModelLimits limits;
  final int motionTriangles;
  Isolate? _isolate;
  ReceivePort? _replies;
  Completer<SendPort>? _port;
  final _pending = <int, Completer<Object?>>{};
  int _next = 0;
  bool _disposed = false;

  Future<SendPort> _start() {
    final ready = _port;
    if (ready != null) return ready.future;
    final port = _port = Completer<SendPort>();
    final replies = _replies = ReceivePort();
    replies.listen(_onReply);
    unawaited(
      Isolate.spawn(
            _workerMain,
            (replies.sendPort, limits, motionTriangles),
            onError: replies.sendPort,
            debugName: 'podgląd modelu 3D',
          )
          .then((isolate) {
            if (_disposed) {
              isolate.kill(priority: Isolate.immediate);
            } else {
              _isolate = isolate;
            }
          })
          .catchError((Object error) {
            if (!port.isCompleted) port.completeError(error);
          }),
    );
    return port.future;
  }

  void _onReply(Object? message) {
    switch (message) {
      case final SendPort port:
        _port?.complete(port);
      case (final int id, final Object? value):
        _pending.remove(id)?.complete(value);
      case _:
        // Nieobsłużony błąd w izolacie (onError): wszystko, na co czekamy, przepada.
        debugPrint('Podgląd modelu: błąd wątku');
        for (final c in _pending.values) {
          c.completeError(const ModelReadException(ModelProblem.corrupted));
        }
        _pending.clear();
    }
  }

  Future<Object?> _ask(Object Function(int id) message) async {
    final port = await _start();
    if (_disposed) throw StateError('zamknięty');
    final id = _next++;
    final reply = _pending[id] = Completer<Object?>();
    port.send(message(id));
    return reply.future;
  }

  @override
  Future<ModelSummary> load(Uint8List bytes, ModelFormat format) async {
    final data = TransferableTypedData.fromList([bytes]);
    final reply = await _ask((id) => (id, 'load', data, format));
    return switch (reply) {
      final ModelSummary summary => summary,
      final ModelReadException error => throw error,
      _ => throw const ModelReadException(ModelProblem.corrupted),
    };
  }

  @override
  Future<ModelFrame> render(ModelFrameRequest request) async {
    final reply = await _ask((id) => (id, 'render', request, null));
    if (reply case (
      final TransferableTypedData data,
      final int w,
      final int h,
      final int micros,
    )) {
      return ModelFrame(data.materialize().asUint8List(), w, h, micros);
    }
    throw StateError('brak klatki');
  }

  @override
  void dispose() {
    _disposed = true;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _replies?.close();
    _pending.clear();
  }
}

void _workerMain((SendPort, ModelLimits, int) args) {
  final (replies, limits, motionTriangles) = args;
  final worker = ModelWorker(limits: limits, motionTriangles: motionTriangles);
  final requests = ReceivePort();
  requests.listen((message) {
    final (id, kind, payload, format) =
        message as (int, String, Object, ModelFormat?);
    switch (kind) {
      case 'load':
        Object reply;
        try {
          final bytes = (payload as TransferableTypedData)
              .materialize()
              .asUint8List();
          for (final _ in worker.load(bytes, format!)) {}
          reply = worker.summary!;
        } on ModelReadException catch (error) {
          reply = error;
        } on Object {
          // Także brak pamięci przy wielkim pliku: komunikat zamiast awarii aplikacji.
          reply = const ModelReadException(ModelProblem.corrupted);
        }
        replies.send((id, reply));
      case 'render':
        final frame = worker.render(payload as ModelFrameRequest);
        replies.send((
          id,
          (
            TransferableTypedData.fromList([frame.pixels]),
            frame.width,
            frame.height,
            frame.micros,
          ),
        ));
    }
  });
  replies.send(requests.sendPort);
}
