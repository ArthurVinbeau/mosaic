import 'dart:io';
import 'dart:math';

import 'package:mosaic/entities/generators/aggressive_generator.dart';
import 'package:test/test.dart';

int median(List<int> values) => (List.of(values)..sort())[values.length ~/ 2];

void main() {
  test('generation speed', () {
    generateAggressiveBoard(50, 50, Random(0));

    double shownRatio = 0;
    List<int> timings(int size, int runs) => [
          for (int seed = 1; seed <= runs; seed++)
            () {
              final watch = Stopwatch()..start();
              final board = generateAggressiveBoard(size, size, Random(seed));
              watch.stop();
              if (size == 100) shownRatio += board.shownCount / (size * size) / runs;
              return watch.elapsedMilliseconds;
            }()
        ];

    final t100 = timings(100, 11);
    final t200 = timings(200, 5);
    final median100 = median(t100), median200 = median(t200);
    // ignore: avoid_print
    print('100x100 median $median100 ms $t100, shown ratio ${shownRatio.toStringAsFixed(3)}; '
        '200x200 median $median200 ms $t200');
    expect(median100, lessThanOrEqualTo(500));
    expect(median200, lessThanOrEqualTo(5 * median100));
  },
      skip: Platform.environment['MOSAIC_BENCH'] == null,
      timeout: const Timeout(Duration(minutes: 10)));
}
