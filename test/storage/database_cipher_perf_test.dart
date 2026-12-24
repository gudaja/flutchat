// F-09: czas i postęp przełączania dużej bazy. Baza z `RC_PERF_KEEP` testu
// `packages/rc_data/test/cipher_perf_test.dart`; tylko z `RC_PERF_DB=<plik>`.
import 'dart:io';

import 'package:flutchat/src/storage/database_cipher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = Platform.environment['RC_PERF_DB'];

  test(
    'włączenie i wyłączenie szyfrowania dużej bazy (pomiar)',
    () async {
      final dir = await Directory.systemTemp.createTemp('f42_perf');
      addTearDown(() => dir.delete(recursive: true));
      final files = DatabaseFiles(dir.path, 'konto');
      await File(source!).copy(files.path);
      final size = File(files.path).lengthSync() ~/ (1024 * 1024);
      final key = generateDatabaseKey();

      Future<void> run(String label, String? from, String? to) async {
        final samples = <String>[];
        final watch = Stopwatch()..start();
        var lastStep = DatabaseConversionStep.prepare;
        final stepStart = <DatabaseConversionStep, int>{};
        await convertDatabase(
          files,
          fromKey: from,
          toKey: to,
          onProgress: (step, fraction) {
            if (step != lastStep || stepStart.isEmpty) {
              stepStart[step] = watch.elapsedMilliseconds;
              lastStep = step;
            }
            samples.add(
              '${watch.elapsedMilliseconds}:${(fraction * 100).floor()}',
            );
          },
        );
        final total = watch.elapsedMilliseconds;
        final steps = [
          for (final step in DatabaseConversionStep.values)
            if (stepStart[step] case final start?) '${step.name} od $start ms',
        ];
        _print('$label ($size MiB): $total ms; ${steps.join(', ')}');
        _print('  postęp (ms:%): ${samples.take(40).join(' ')}');
      }

      await run('włączenie', null, key);
      expect(files.state(), DatabaseFileState.encrypted);
      await run('wyłączenie', key, null);
      expect(files.state(), DatabaseFileState.plain);
    },
    timeout: const Timeout(Duration(minutes: 20)),
    skip: source == null ? 'tylko z RC_PERF_DB=<plik bazy>' : false,
  );
}

// ignore: avoid_print
void _print(String line) => print(line);
