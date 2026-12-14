import 'dart:math';

import 'package:mosaic/entities/generators/aggressive_generator.dart';
import 'package:test/test.dart';

import '../helpers/simple_rule_solver.dart';

int referenceGreedyShownCount(PreparedBoard prepared) {
  final d = prepared.derivation;
  final shown = List.of(d.shown);
  for (final c in prepared.candidateOrder) {
    if (!shown[c]) continue;
    shown[c] = false;
    if (!solvesWithSimpleRule(d.height, d.width, d.clues, shown)) shown[c] = true;
  }
  return shown.where((s) => s).length;
}

void main() {
  test('25x25 boards are within 1.5 points of the exact greedy reference', () {
    double local = 0, reference = 0;
    for (int seed = 1; seed <= 40; seed++) {
      reference += referenceGreedyShownCount(prepareBoard(25, 25, Random(seed))) / 625;
      local += minimizeLocally(prepareBoard(25, 25, Random(seed))).shownCount / 625;
    }
    // ignore: avoid_print
    print('shown ratio: local ${(local / 40).toStringAsFixed(4)}, reference ${(reference / 40).toStringAsFixed(4)}');
    expect(local / 40, lessThanOrEqualTo(reference / 40 + 0.015));
  });
}
