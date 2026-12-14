import 'dart:async';
import 'dart:math';

import 'package:mosaic/entities/board.dart';
import 'package:mosaic/entities/cell.dart';
import 'package:mosaic/utils/config.dart';
import 'package:test/test.dart';

import 'helpers/simple_rule_solver.dart';

void main() {
  group("Board save & load", () {
    test("board toString should be valid", () {
      const height = 8;
      const width = 9;
      const boardSize = height * width;
      final board = Board(height: height, width: width);
      final desc = board.newGameDesc();

      final rand = Random();

      for (int k = 0; k < boardSize / 2; k++) {
        int n = rand.nextInt(boardSize);
        final cell = board.cells[(n / width).floor()][n % width];
        cell.error = rand.nextBool();
        cell.full = rand.nextBool();
        cell.state = {1: true, 2: false}[rand.nextInt(3)];
      }

      final str = board.toString();
      final parts = str.split(";");
      logger.d(parts);

      expect(parts.length, 5);
      expect(parts[0], height.toString());
      expect(parts[1], width.toString());
      expect(parts[2], desc);
      expect(RegExp(r"[a-z0-9]+").stringMatch(desc), desc);
      expect(RegExp(r"([1-2][b-z]?)+").stringMatch(parts[3]), parts[3]);
      expect(RegExp(r"([0-2][b-z]?)+").stringMatch(parts[4]), parts[4]);
    });

    test("board from string should be the same", () {
      const height = 8;
      const width = 9;
      const boardSize = height * width;
      final board = Board(height: height, width: width);
      board.newGameDesc();

      final rand = Random();
      int count, empty;
      for (int k = 0; k < boardSize / 2; k++) {
        int n = rand.nextInt(boardSize);
        final cell = board.cells[(n / width).floor()][n % width];
        cell.state = {1: true, 2: false}[rand.nextInt(3)];
      }

      for (int i = 0; i < height; i++) {
        for (int j = 0; j < width; j++) {
          final cell = board.cells[i][j];
          if (!cell.shown) continue;
          empty = count = 0;
          Board.iterateOnSquare(board.cells, i, j, (Cell cell, i, j) {
            count += (cell.state ?? false) ? 1 : 0;
            empty += cell.state == null ? 1 : 0;
          });
          cell.error = count > cell.clue || count < cell.clue && empty == 0;
          cell.complete = empty == 0;
        }
      }

      final str = board.toString();

      final newBoard = Board.fromString(str);
      expect(newBoard.height, height);
      expect(newBoard.width, width);
      expect(newBoard.toString(), str);
      logger.d(newBoard.toString().split(";"));

      Cell a, b;
      for (int i = 0; i < height; i++) {
        for (int j = 0; j < width; j++) {
          a = board.cells[i][j];
          b = newBoard.cells[i][j];
          final reason = "$i, $j:\nexpected: $a\nactual: $b";
          expect(b.value, a.value, reason: reason);
          expect(b.state, a.state, reason: reason);
          expect(b.shown, a.shown, reason: reason);
          if (a.shown) {
            expect(b.clue, a.clue, reason: reason);
            expect(b.error, a.error, reason: reason);
            expect(b.complete, a.complete, reason: reason);
          }
        }
      }
    });
  });

  group('clue description', () {
    List<List<Cell>> row(int hiddenRun) => [
          [
            Cell(value: false, shown: true, clue: 1),
            for (int k = 0; k < hiddenRun; k++) Cell(value: false, shown: false),
            Cell(value: false, shown: true, clue: 2),
          ]
        ];

    test('encodes hidden runs like mosaic.c', () {
      expect(Board.encodeClues(row(25)), '1y2');
      expect(Board.encodeClues(row(26)), '1z2');
      expect(Board.encodeClues(row(27)), '1za2');
      expect(Board.encodeClues(row(28)), '1zb2');
      expect(Board.encodeClues(row(53)), '1zza2');
    });

    test('long hidden runs survive save and load', () {
      for (final run in [25, 26, 27, 28, 53]) {
        final loaded = Board.fromString('1;${run + 2};${Board.encodeClues(row(run))};;');
        final last = loaded.cells[0][run + 1];
        expect(last.shown, isTrue, reason: 'run $run');
        expect(last.clue, 2, reason: 'run $run');
        expect(loaded.cells[0].where((c) => c.shown).length, 2, reason: 'run $run');
      }
    });
  });

  group('seeds', () {
    test('export includes the generator version', () {
      expect(Board(height: 8, width: 9, seed: 123).exportSeed(), '8;9;123;2');
      expect(Board(height: 8, width: 9, seed: 123, generatorVersion: 1).exportSeed(), '8;9;123;1');
    });

    test('legacy and versioned seeds are parsed', () {
      final legacy = Board.fromSeed('8;9;123')!;
      expect([legacy.height, legacy.width, legacy.seed, legacy.generatorVersion], [8, 9, 123, 1]);
      expect(Board.fromSeed('8;9;123;1')!.generatorVersion, 1);
      expect(Board.fromSeed('8;9;123;2')!.generatorVersion, 2);
    });

    test('invalid seeds are rejected', () {
      for (final s in ['', '8;9', '2;9;123', '8;2;123', '8;9;-1', '8;9;abc;2', '8;9;123;3', '8;9;123;2;5']) {
        expect(Board.fromSeed(s), isNull, reason: s);
      }
    });

    test('version 2 boards survive save and load', () {
      for (int seed = 1; seed <= 5; seed++) {
        final board = Board(height: 100, width: 100, seed: seed)..newGameDesc();
        final loaded = Board.fromString(board.toString());
        for (int i = 0; i < 100; i++) {
          for (int j = 0; j < 100; j++) {
            final a = board.cells[i][j], b = loaded.cells[i][j];
            expect(b.shown, a.shown, reason: 'seed $seed ($i, $j)');
            if (a.shown) expect(b.clue, a.clue, reason: 'seed $seed ($i, $j)');
          }
        }
      }
    });

    test('version 2 is the default and is solvable', () {
      final board = Board(height: 20, width: 30, seed: 9)..newGameDesc();
      expect(board.generatorVersion, 2);
      expect(cellsSolveWithSimpleRule(board.cells), isTrue);
    });
  });

  group('legacy generator', () {
    const legacyImageSeed42 = '1c2b1d2g12g121c2e1212e121d2f1b2121d2';

    test('keeps the image of a seed', () {
      final board = Board(height: 8, width: 8, seed: 42, generatorVersion: 1)..newGameDesc();
      expect(board.toString().split(';')[3], legacyImageSeed42);
    });

    test('boards are solvable by the simple rule, including wide ones', () {
      for (final size in [
        [8, 8],
        [10, 20],
        [8, 12],
        [20, 10]
      ]) {
        for (int seed = 1; seed <= 150; seed++) {
          final board = Board(height: size[0], width: size[1], seed: seed, generatorVersion: 1)..newGameDesc();
          final reason = '${size[0]}x${size[1]} seed $seed';
          expect(cluesMatchValues(board.cells), isTrue, reason: reason);
          expect(cellsSolveWithSimpleRule(board.cells), isTrue, reason: reason);
        }
      }
    });
  });

  group("board generation", () {
    test("Board should be complete and empty", () {
      final sizes = [[3, 3], [8, 8], [25, 25], [100, 100], [50, 10]];

      final debugStreamController = StreamController<BoardGenerationStep>();
      final List<BoardGenerationStep> steps = [];
      debugStreamController.stream.listen(steps.add);
      for (var size in sizes) {
        final board = Board(height: size[0], width: size[1], generatorVersion: 1);
        board.newGameDesc(debugStreamSink: debugStreamController.sink);

        expect(board.height, size[0]);
        expect(board.width, size[1]);
        expect(board.cells.length, size[0]);

        for (int i = 0; i < size[0]; i++) {
          expect(board.cells[i].length, size[1]);
          for (int j = 0; j < size[1]; j++) {
            final cell = board.cells[i][j];

            expect(cell.state, null);
            expect(cell.clue, greaterThan(-2));
            expect(cell.clue, lessThan(10));
          }
        }
      }
    });
  });
}
