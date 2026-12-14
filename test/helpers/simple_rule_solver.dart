import 'dart:collection';

import 'package:mosaic/entities/cell.dart';

const _unknown = 0, _black = 1, _white = 2;

List<int> _neighbourhood(int height, int width, int k) {
  final i = k ~/ width, j = k % width;
  return [
    for (int ni = i - 1; ni <= i + 1; ni++)
      for (int nj = j - 1; nj <= j + 1; nj++)
        if (ni >= 0 && ni < height && nj >= 0 && nj < width) ni * width + nj
  ];
}

bool solvesWithSimpleRule(int height, int width, List<int> clues, List<bool> shown) {
  final size = height * width;
  final state = List.filled(size, _unknown);
  final inQueue = List.filled(size, false);
  final queue = ListQueue<int>();
  for (int k = 0; k < size; k++) {
    if (shown[k]) {
      queue.add(k);
      inQueue[k] = true;
    }
  }

  while (queue.isNotEmpty) {
    final c = queue.removeFirst();
    inQueue[c] = false;
    final around = _neighbourhood(height, width, c);
    int black = 0, unknown = 0;
    for (final x in around) {
      if (state[x] == _black) black++;
      if (state[x] == _unknown) unknown++;
    }
    if (black > clues[c] || black + unknown < clues[c]) return false;
    if (unknown == 0) continue;
    final int colour;
    if (black == clues[c]) {
      colour = _white;
    } else if (black + unknown == clues[c]) {
      colour = _black;
    } else {
      continue;
    }
    for (final x in around) {
      if (state[x] != _unknown) continue;
      state[x] = colour;
      for (final y in _neighbourhood(height, width, x)) {
        if (shown[y] && !inQueue[y]) {
          queue.add(y);
          inQueue[y] = true;
        }
      }
    }
  }

  return !state.contains(_unknown);
}

bool cellsSolveWithSimpleRule(List<List<Cell>> cells) {
  final height = cells.length, width = cells[0].length;
  return solvesWithSimpleRule(
    height,
    width,
    [for (final row in cells) for (final cell in row) cell.clue],
    [for (final row in cells) for (final cell in row) cell.shown],
  );
}

bool cluesMatchValues(List<List<Cell>> cells) {
  final height = cells.length, width = cells[0].length;
  final values = [for (final row in cells) for (final cell in row) cell.value];
  for (int k = 0; k < height * width; k++) {
    final cell = cells[k ~/ width][k % width];
    if (!cell.shown) continue;
    if (_neighbourhood(height, width, k).where((x) => values[x]).length != cell.clue) return false;
  }
  return true;
}
