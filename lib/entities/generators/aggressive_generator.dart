import 'dart:math';

import 'package:mosaic/entities/cell.dart';
import 'package:mosaic/entities/generators/derivation.dart';
import 'package:mosaic/entities/generators/local_removal.dart';

const int defaultWindowRadius = 5;

class PreparedBoard {
  final Derivation derivation;
  final List<int> candidateOrder;

  PreparedBoard(this.derivation, this.candidateOrder);
}

class GeneratedBoard {
  final int height;
  final int width;
  final List<bool> values;
  final List<int> clues;
  final List<bool> shown;

  GeneratedBoard(this.height, this.width, this.values, this.clues, this.shown);

  int get shownCount => shown.where((s) => s).length;

  List<List<Cell>> toCells() => List.generate(
      height,
      (i) => List.generate(width, (j) {
            final k = i * width + j;
            return Cell(value: values[k], clue: clues[k], shown: shown[k]);
          }));
}

PreparedBoard prepareBoard(int height, int width, Random random) {
  final size = height * width;
  final values = List.generate(size, (_) => random.nextBool());
  late Derivation derivation;
  while (true) {
    final clues = Derivation.computeClues(height, width, values);
    final order = List.generate(size, (k) => k)..shuffle(random);
    derivation = Derivation.solveAsFarAsPossible(height, width, values, clues, List.filled(size, true), order);
    if (derivation.isComplete) break;

    final redraw = List.filled(size, false);
    for (int k = 0; k < size; k++) {
      if (derivation.cellTime[k] != neverFired) continue;
      for (final x in derivation.neighbourhood(k)) {
        redraw[x] = true;
      }
    }
    for (int k = 0; k < size; k++) {
      if (redraw[k]) values[k] = random.nextBool();
    }
  }

  for (int k = 0; k < size; k++) {
    if (derivation.fireTime[k] == neverFired) derivation.shown[k] = false;
  }
  final candidates = [
    for (int k = 0; k < size; k++)
      if (derivation.shown[k]) k
  ]..shuffle(random);
  return PreparedBoard(derivation, candidates);
}

GeneratedBoard minimizeLocally(PreparedBoard prepared, {int windowRadius = defaultWindowRadius}) {
  final d = prepared.derivation;
  for (final clue in prepared.candidateOrder) {
    if (d.shown[clue]) tryRemoveLocally(d, clue, windowRadius);
  }
  return GeneratedBoard(d.height, d.width, d.values, d.clues, List.of(d.shown));
}

GeneratedBoard generateAggressiveBoard(int height, int width, Random random,
        {int windowRadius = defaultWindowRadius}) =>
    minimizeLocally(prepareBoard(height, width, random), windowRadius: windowRadius);
