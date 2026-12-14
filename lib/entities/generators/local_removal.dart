import 'dart:collection';
import 'dart:math';

import 'package:mosaic/entities/generators/derivation.dart';

class _Scratch {
  final List<int> determinedStamp;
  final List<int> queuedStamp;
  SplayTreeMap<double, int>? firingsByTime;
  int check = 0;

  _Scratch(int size)
      : determinedStamp = List.filled(size, 0),
        queuedStamp = List.filled(size, 0);

  SplayTreeMap<double, int> firingsOf(Derivation d) {
    final existing = firingsByTime;
    if (existing != null) return existing;
    final built = SplayTreeMap<double, int>();
    for (int k = 0; k < d.fireTime.length; k++) {
      if (d.fireTime[k] != neverFired) built[d.fireTime[k]] = k;
    }
    return firingsByTime = built;
  }
}

class _LocalFiring {
  final int clue;
  final List<int> cells;

  _LocalFiring(this.clue, this.cells);
}

final _scratches = Expando<_Scratch>();

const double _minimumGap = 1e-9;

bool tryRemoveLocally(Derivation d, int clue, int windowRadius) {
  final firings = _localFirings(d, clue, windowRadius);
  if (firings == null) return false;

  final scratch = _scratches[d]!;
  final byTime = scratch.firingsOf(d);
  final removedAt = d.fireTime[clue];
  final previous = byTime.lastKeyBefore(removedAt) ?? removedAt - 1;
  final step = (removedAt - previous) / (firings.length + 1);
  if (step < _minimumGap) {
    d.renumberTimes();
    scratch.firingsByTime = null;
    return tryRemoveLocally(d, clue, windowRadius);
  }

  final losers = <int>[];
  for (int n = 0; n < firings.length; n++) {
    final firing = firings[n];
    final time = previous + step * (n + 1);
    for (final x in firing.cells) {
      final former = d.derivedBy[x];
      if (former != firing.clue) {
        d.determined[former].remove(x);
        losers.add(former);
      }
      d.derivedBy[x] = firing.clue;
      d.cellTime[x] = time;
    }
    if (d.fireTime[firing.clue] != neverFired) byTime.remove(d.fireTime[firing.clue]);
    byTime[time] = firing.clue;
    d.fireTime[firing.clue] = time;
    d.determined[firing.clue] = firing.cells;
  }

  byTime.remove(removedAt);
  d.shown[clue] = false;
  d.fireTime[clue] = neverFired;
  d.determined[clue] = [];
  for (final loser in losers) {
    if (d.determined[loser].isEmpty && d.fireTime[loser] != neverFired) {
      byTime.remove(d.fireTime[loser]);
      d.shown[loser] = false;
      d.fireTime[loser] = neverFired;
    }
  }
  return true;
}

List<_LocalFiring>? _localFirings(Derivation d, int clue, int windowRadius) {
  final scratch = _scratches[d] ??= _Scratch(d.height * d.width);
  final stamp = ++scratch.check;
  final removedAt = d.fireTime[clue];
  final ci = clue ~/ d.width, cj = clue % d.width;
  final iMin = max(0, ci - windowRadius), iMax = min(d.height - 1, ci + windowRadius);
  final jMin = max(0, cj - windowRadius), jMax = min(d.width - 1, cj + windowRadius);
  bool inWindow(int k) {
    final i = k ~/ d.width, j = k % d.width;
    return i >= iMin && i <= iMax && j >= jMin && j <= jMax;
  }

  final queue = ListQueue<int>();
  for (int i = iMin; i <= iMax; i++) {
    for (int j = jMin; j <= jMax; j++) {
      final k = i * d.width + j;
      if (k != clue && d.shown[k]) {
        queue.add(k);
        scratch.queuedStamp[k] = stamp;
      }
    }
  }

  final firings = <_LocalFiring>[];
  while (queue.isNotEmpty) {
    final e = queue.removeFirst();
    scratch.queuedStamp[e] = 0;
    final around = d.neighbourhood(e);
    int black = 0, unknown = 0;
    for (final x in around) {
      if (d.cellTime[x] < removedAt || scratch.determinedStamp[x] == stamp) {
        if (d.values[x]) black++;
      } else {
        unknown++;
      }
    }
    if (unknown == 0 || (black != d.clues[e] && black + unknown != d.clues[e])) continue;

    final cells = <int>[];
    for (final x in around) {
      if (d.cellTime[x] < removedAt || scratch.determinedStamp[x] == stamp) continue;
      scratch.determinedStamp[x] = stamp;
      cells.add(x);
      for (final y in d.neighbourhood(x)) {
        if (y != clue && d.shown[y] && scratch.queuedStamp[y] != stamp && inWindow(y)) {
          queue.add(y);
          scratch.queuedStamp[y] = stamp;
        }
      }
    }
    firings.add(_LocalFiring(e, cells));
  }

  for (final x in d.determined[clue]) {
    if (scratch.determinedStamp[x] != stamp) return null;
  }
  return firings;
}
