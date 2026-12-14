import 'dart:math';

import 'package:mosaic/entities/generators/derivation.dart';
import 'package:test/test.dart';

List<bool> image(int h, int w, int seed) {
  final r = Random(seed);
  return List.generate(h * w, (_) => r.nextBool());
}

Derivation? solveImage(int h, int w, int seed) {
  final values = image(h, w, seed);
  return Derivation.solve(h, w, values, Derivation.computeClues(h, w, values), List.filled(h * w, true),
      List.generate(h * w, (k) => k)..shuffle(Random(seed)));
}

Derivation firstSolvable(int h, int w) {
  for (int seed = 1;; seed++) {
    final d = solveImage(h, w, seed);
    if (d != null) return d;
  }
}

List<int> firedByTime(Derivation d) =>
    [for (int k = 0; k < d.fireTime.length; k++) if (d.fireTime[k] != neverFired) k]
      ..sort((a, b) => d.fireTime[a].compareTo(d.fireTime[b]));

void main() {
  test('solves an all-white board from its centre clue alone', () {
    final values = List.filled(9, false);
    final d = Derivation.solve(3, 3, values, Derivation.computeClues(3, 3, values), List.filled(9, true),
        [4, 0, 1, 2, 3, 5, 6, 7, 8])!;
    expect(d.isValid(), isTrue);
    expect(d.fireTime.where((t) => t != neverFired).length, 1);
  });

  test('returns null when the clues do not determine every cell', () {
    final values = [true, false, false, true];
    final shown = [false, false, false, false];
    expect(Derivation.solve(2, 2, values, Derivation.computeClues(2, 2, values), shown, [0, 1, 2, 3]), isNull);
  });

  test('a full solve of a random image is a valid trace', () {
    int solved = 0;
    for (int seed = 1; seed <= 20; seed++) {
      final d = solveImage(25, 25, seed);
      if (d == null) continue;
      solved++;
      expect(d.isValid(), isTrue, reason: 'seed $seed');
    }
    expect(solved, greaterThan(0));
  });

  test('isValid rejects a trace whose firing order is broken', () {
    final d = firstSolvable(25, 25);
    final fired = firedByTime(d);
    expect(fired.length, greaterThan(1));
    final first = fired.first, last = fired.last;
    final tFirst = d.fireTime[first], tLast = d.fireTime[last];
    d.fireTime[first] = tLast;
    d.fireTime[last] = tFirst;
    for (final x in d.determined[first]) {
      d.cellTime[x] = tLast;
    }
    for (final x in d.determined[last]) {
      d.cellTime[x] = tFirst;
    }
    expect(d.isValid(), isFalse);
  });

  test('renumberTimes keeps the trace valid', () {
    final d = firstSolvable(25, 25);
    for (int k = 0; k < d.fireTime.length; k++) {
      if (d.fireTime[k] != neverFired) d.fireTime[k] *= 1e-6;
      d.cellTime[k] *= 1e-6;
    }
    d.renumberTimes();
    expect(d.isValid(), isTrue);
    final times = firedByTime(d).map((k) => d.fireTime[k]).toList();
    expect(times, [for (int t = 1; t <= times.length; t++) t.toDouble()]);
  });
}
