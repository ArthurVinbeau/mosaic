import 'dart:collection';

const double neverFired = double.infinity;

class Derivation {
  final int height;
  final int width;
  final List<bool> values;
  final List<int> clues;
  final List<bool> shown;
  final List<double> cellTime;
  final List<int> derivedBy;
  final List<double> fireTime;
  final List<List<int>> determined;
  final List<List<int>> _neighbours;

  Derivation._(this.height, this.width, this.values, this.clues, this.shown)
      : cellTime = List.filled(height * width, neverFired),
        derivedBy = List.filled(height * width, -1),
        fireTime = List.filled(height * width, neverFired),
        determined = List.generate(height * width, (_) => <int>[]),
        _neighbours = _computeNeighbours(height, width);

  static List<List<int>> _computeNeighbours(int height, int width) => List.generate(height * width, (k) {
        final i = k ~/ width, j = k % width;
        return List<int>.unmodifiable([
          for (int ni = i - 1; ni <= i + 1; ni++)
            for (int nj = j - 1; nj <= j + 1; nj++)
              if (ni >= 0 && ni < height && nj >= 0 && nj < width) ni * width + nj
        ]);
      });

  static List<int> computeClues(int height, int width, List<bool> values) {
    final neighbours = _computeNeighbours(height, width);
    return List.generate(height * width, (k) => neighbours[k].where((x) => values[x]).length);
  }

  static Derivation? solve(int height, int width, List<bool> values, List<int> clues, List<bool> shown,
      List<int> queueOrder) {
    final d = solveAsFarAsPossible(height, width, values, clues, shown, queueOrder);
    return d.isComplete ? d : null;
  }

  static Derivation solveAsFarAsPossible(int height, int width, List<bool> values, List<int> clues,
      List<bool> shown, List<int> queueOrder) {
    final d = Derivation._(height, width, values, clues, List.of(shown));
    final inQueue = List.filled(height * width, false);
    final queue = ListQueue<int>();
    for (final k in queueOrder) {
      if (d.shown[k] && !inQueue[k]) {
        queue.add(k);
        inQueue[k] = true;
      }
    }

    double time = 0;
    while (queue.isNotEmpty) {
      final c = queue.removeFirst();
      inQueue[c] = false;
      if (d.fireTime[c] != neverFired) continue;
      final around = d._neighbours[c];
      int black = 0, unknown = 0;
      for (final x in around) {
        if (d.cellTime[x] == neverFired) {
          unknown++;
        } else if (values[x]) {
          black++;
        }
      }
      if (unknown == 0 || (black != clues[c] && black + unknown != clues[c])) continue;

      time += 1;
      d.fireTime[c] = time;
      for (final x in around) {
        if (d.cellTime[x] != neverFired) continue;
        d.cellTime[x] = time;
        d.derivedBy[x] = c;
        d.determined[c].add(x);
        for (final y in d._neighbours[x]) {
          if (d.shown[y] && d.fireTime[y] == neverFired && !inQueue[y]) {
            queue.add(y);
            inQueue[y] = true;
          }
        }
      }
    }

    return d;
  }

  bool get isComplete => !cellTime.contains(neverFired);

  List<int> neighbourhood(int k) => _neighbours[k];

  List<int> _firedInOrder() => [
        for (int k = 0; k < fireTime.length; k++)
          if (fireTime[k] != neverFired) k
      ]..sort((a, b) => fireTime[a].compareTo(fireTime[b]));

  bool isValid() {
    for (int k = 0; k < fireTime.length; k++) {
      final fired = fireTime[k] != neverFired;
      if (fired && (!shown[k] || determined[k].isEmpty)) return false;
      if (!fired && determined[k].isNotEmpty) return false;
    }

    final known = List.filled(height * width, false);
    double previous = double.negativeInfinity;
    for (final c in _firedInOrder()) {
      final t = fireTime[c];
      if (t <= previous) return false;
      previous = t;

      int black = 0;
      final unknownAround = <int>[];
      for (final x in _neighbours[c]) {
        if (known[x]) {
          if (values[x]) black++;
        } else {
          unknownAround.add(x);
        }
      }
      final bool colour;
      if (black == clues[c]) {
        colour = false;
      } else if (black + unknownAround.length == clues[c]) {
        colour = true;
      } else {
        return false;
      }

      final expected = Set.of(unknownAround);
      if (determined[c].length != expected.length || !determined[c].every(expected.contains)) return false;
      for (final x in determined[c]) {
        if (values[x] != colour || cellTime[x] != t || derivedBy[x] != c) return false;
        known[x] = true;
      }
    }

    return !known.contains(false);
  }

  void renumberTimes() {
    final fired = _firedInOrder();
    for (int n = 0; n < fired.length; n++) {
      final c = fired[n];
      fireTime[c] = n + 1.0;
      for (final x in determined[c]) {
        cellTime[x] = n + 1.0;
      }
    }
  }
}
