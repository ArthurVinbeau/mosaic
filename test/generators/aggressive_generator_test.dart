import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:mosaic/entities/generators/aggressive_generator.dart';
import 'package:mosaic/entities/generators/derivation.dart';
import 'package:test/test.dart';

import '../helpers/simple_rule_solver.dart';

void _generateAndCheck(List<Object> args) {
  final send = args[0] as SendPort;
  final height = args[1] as int, width = args[2] as int, seed = args[3] as int;
  final board = generateAggressiveBoard(height, width, Random(seed));
  send.send(solvesWithSimpleRule(height, width, board.clues, board.shown) && cluesMatchValues(board.toCells()));
}

Future<bool?> generatesSolvableBoardWithin(Duration budget, int height, int width, int seed) async {
  final port = ReceivePort();
  final isolate = await Isolate.spawn(_generateAndCheck, <Object>[port.sendPort, height, width, seed]);
  try {
    return await port.first.timeout(budget, onTimeout: () => null) as bool?;
  } finally {
    isolate.kill(priority: Isolate.immediate);
    port.close();
  }
}

void main() {
  test('elongated boards finish quickly and are solvable', () async {
    for (final s in [
      [3, 50],
      [3, 100],
      [100, 3],
      [6, 100],
      [10, 100],
      [100, 10],
    ]) {
      for (int seed = 1; seed <= 3; seed++) {
        final result = await generatesSolvableBoardWithin(const Duration(seconds: 5), s[0], s[1], seed);
        expect(result, isTrue, reason: '${s[0]}x${s[1]} seed $seed (null = still running after 5 s)');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  const sizes = [
    [3, 3],
    [3, 4],
    [5, 5],
    [8, 8],
    [3, 12],
    [12, 3],
    [10, 20],
    [20, 10],
    [25, 25],
  ];

  test('boards are consistent and solvable by the simple rule', () {
    for (final s in sizes) {
      for (int seed = 1; seed <= 50; seed++) {
        final board = generateAggressiveBoard(s[0], s[1], Random(seed));
        final cells = board.toCells();
        final reason = '${s[0]}x${s[1]} seed $seed';
        expect(cells.length, s[0], reason: reason);
        expect(cells.every((r) => r.length == s[1]), isTrue, reason: reason);
        expect(cluesMatchValues(cells), isTrue, reason: reason);
        expect(solvesWithSimpleRule(s[0], s[1], board.clues, board.shown), isTrue, reason: reason);
      }
    }
  });

  test('the trace stays valid after minimisation on large boards', () {
    for (final s in [
      [50, 50],
      [100, 100]
    ]) {
      for (int seed = 1; seed <= 3; seed++) {
        final prepared = prepareBoard(s[0], s[1], Random(seed));
        minimizeLocally(prepared);
        final d = prepared.derivation;
        final reason = '${s[0]}x${s[1]} seed $seed';
        expect(d.isValid(), isTrue, reason: reason);
        for (int k = 0; k < d.shown.length; k++) {
          expect(d.shown[k], d.fireTime[k] != neverFired, reason: '$reason clue $k');
        }
      }
    }
  });

  test('same seed, same board', () {
    final a = generateAggressiveBoard(30, 40, Random(7));
    final b = generateAggressiveBoard(30, 40, Random(7));
    expect(b.values, a.values);
    expect(b.clues, a.clues);
    expect(b.shown, a.shown);
  });

  test('removes clues beyond the unused ones', () {
    final prepared = prepareBoard(25, 25, Random(3));
    final before = prepared.derivation.shown.where((s) => s).length;
    expect(minimizeLocally(prepared).shownCount, lessThan(before));
  });
}
