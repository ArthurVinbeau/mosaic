# Aggressive Board Generator (v2) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Generate boards with the character of `mosaic.c`'s aggressive mode (uniform image, every clue necessary) at 100x100 within the mobile time budget, behind a versioned seed format.

**Architecture:** A pure-Dart generator in `lib/entities/generators/` keeps a *derivation trace* of the simple-rule solve (who determined each cell, and when). Greedy removal validates each candidate with a bounded local propagation that keeps the trace valid, instead of re-solving the whole board. `Board` dispatches on a generator version (1 = `_genV7`, 2 = new). The spec's "same image, same hidden-unused set, same candidate order" comparison with an exact greedy reference is obtained by splitting the generator into `prepareBoard` and `minimizeLocally`, so a test can run the exact reference on the same prepared board.

**Tech Stack:** Dart (language version 2.16 from `pubspec.yaml`), Flutter 3.50, `package:test` / `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-14-aggressive-board-generator-design.md`

## Global Constraints

- Language version is 2.16 (`sdk: ">=2.16.2 <3.0.0"`): no records, patterns, switch expressions or class modifiers.
- Files under `lib/entities/generators/` import only `dart:` libraries, `package:meta` and `package:mosaic/entities/cell.dart` (no Flutter, no logger).
- Determinism: no iteration over hash-ordered collections; use index lists and arrays. Same `(height, width, seed, version)` → same board.
- Every board is solvable from its shown clues with the simple rule alone (unknown neighbours all black when `black + unknown == clue`, all white when `black == clue`).
- Seed format: `height;width;seed;version`; 3-part seeds are version 1.
- Minimality: on 25x25, mean shown-clue ratio ≤ exact greedy reference + 0.015.
- Speed: 100x100 median ≤ 500 ms under `flutter test`; 200x200 median ≤ 5 × the 100x100 median.
- No comments explaining why (repo owner's rule); match surrounding comment density.
- Commits: one concern each, English subject under 120 chars, ending with the trailer `Co-Authored-By: Claude <noreply@anthropic.com>`; write the message to a temp file and use `git commit -F <file>`.
- Shell is PowerShell. `flutter pub get` rewrites `analysis_options.yaml`; never commit that file, `pubspec.lock` or `lib/l10n/*` unless the task says so (`git checkout -- analysis_options.yaml` before committing).

## Review Focus

- Extreme non-square boards (3x12, 12x3): window bounds and row/column indexing in the local check must not swap `i` and `j` — sizes added to Task 5's invariant test.
- Legacy 3-part seeds must keep their image after the index fix and after the default version becomes 2 — snapshot test in Task 3, re-pinned to version 1 in Task 7.
- Repeated time insertions in the same gap on large boards (double precision) must not corrupt the trace — `isValid()` after minimisation on 50x50 and 100x100 in Task 5, renumbering test in Task 4.
- Long hidden runs on v2 boards across save/load — 100x100 v2 round-trip test in Task 7.
- Tiny boards (3x3, 3x4 theme preview) must terminate despite redraws — sizes in Task 5's invariant test.

---

### Task 1: Fix the flaky board round-trip test

**Files:**
- Modify: `test/board_test.dart:58-67`

**Interfaces:**
- Consumes: nothing.
- Produces: a deterministic "board from string should be the same" test.

- [ ] **Step 1: Reproduce the flakiness**

Run (PowerShell): `1..10 | ForEach-Object { flutter test test/board_test.dart --plain-name "board from string should be the same" 2>&1 | Select-String -Pattern 'All tests passed|Some tests failed' }`
Expected: at least one `Some tests failed`.

- [ ] **Step 2: Recompute `error` and `complete` for every shown cell**

Replace the loop over `coords` with a loop over every cell whose `shown` is true, using the same formula as today (`error = count > clue || count < clue && empty == 0`, `complete = empty == 0`). Drop the now-unused `coords` list.

- [ ] **Step 3: Verify it is stable**

Run the Step 1 command again. Expected: ten `All tests passed`.

- [ ] **Step 4: Commit**

Message: `test: recompute error for every shown cell in the board round-trip test`

---

### Task 2: Count the 27th hidden cell when encoding clue descriptions

**Files:**
- Modify: `lib/entities/board.dart:138-174` (`newGameDesc`)
- Test: `test/board_test.dart` (new group "clue description")

**Interfaces:**
- Consumes: `Cell` (`lib/entities/cell.dart`).
- Produces: `static String Board.encodeClues(List<List<Cell>> cells)`, used by `newGameDesc`.

- [ ] **Step 1: Write the failing test**

```dart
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
```

- [ ] **Step 2: Run it to see it fail**

Run: `flutter test test/board_test.dart --plain-name "clue description"`
Expected: FAIL (`encodeClues` is not defined).

- [ ] **Step 3: Implement `static String encodeClues(List<List<Cell>> cells)`**

Move the compression loop out of `newGameDesc` into it; when the counter has reached `'z'`, emit `'z'`, reset, then count the current hidden cell (as `mosaic.c` does with `space_count++` after the reset). `newGameDesc` calls it and keeps its logging and `_gameDesc` assignment.

- [ ] **Step 4: Run the test file**

Run: `flutter test test/board_test.dart`
Expected: all tests pass.

- [ ] **Step 5: Commit**

Message: `fix: count the 27th hidden cell when encoding clue descriptions`

---

### Task 3: Hide the right cell in the legacy generator

**Files:**
- Create: `test/helpers/simple_rule_solver.dart`
- Modify: `lib/entities/board.dart:309`
- Test: `test/board_test.dart` (new group "legacy generator")

**Interfaces:**
- Consumes: `Cell`.
- Produces (test helpers, independent from `lib/`):
  - `bool solvesWithSimpleRule(int height, int width, List<int> clues, List<bool> shown)` — worklist propagation over shown clues, row-major flat lists; true iff every cell gets determined and no contradiction occurs.
  - `bool cellsSolveWithSimpleRule(List<List<Cell>> cells)` — wrapper over `cell.clue` / `cell.shown`.
  - `bool cluesMatchValues(List<List<Cell>> cells)` — every shown clue equals the number of `value == true` cells in its 3x3.

- [ ] **Step 1: Capture the image snapshot of seed 42 before any change**

Run a throwaway test printing `(Board(height: 8, width: 8, seed: 42)..newGameDesc()).toString().split(';')[3]`; keep the printed string as the constant `legacyImageSeed42` in the new test group.

- [ ] **Step 2: Write the tests**

```dart
group('legacy generator', () {
  test('keeps the image of a seed', () {
    final board = Board(height: 8, width: 8, seed: 42)..newGameDesc();
    expect(board.toString().split(';')[3], legacyImageSeed42);
  });

  test('boards are solvable by the simple rule, including wide ones', () {
    for (final size in [[8, 8], [10, 20], [8, 12], [20, 10]]) {
      for (int seed = 1; seed <= 150; seed++) {
        final board = Board(height: size[0], width: size[1], seed: seed)..newGameDesc();
        final reason = '${size[0]}x${size[1]} seed $seed';
        expect(cluesMatchValues(board.cells), isTrue, reason: reason);
        expect(cellsSolveWithSimpleRule(board.cells), isTrue, reason: reason);
      }
    }
  });
});
```

- [ ] **Step 3: Run them to see the second one fail**

Run: `flutter test test/board_test.dart --plain-name "legacy generator"`
Expected: "keeps the image" passes; "solvable" fails (unsolvable 8x8 boards or a `RangeError` on 10x20).

- [ ] **Step 4: Fix the index**

`list[e.j][e.j]` → `list[e.i][e.j]` at `lib/entities/board.dart:309`.

- [ ] **Step 5: Run the test file**

Run: `flutter test test/board_test.dart`
Expected: all tests pass.

- [ ] **Step 6: Commit**

Message: `fix: hide the unused clue's own cell in the legacy generator`

---

### Task 4: Simple-rule derivation trace

**Files:**
- Create: `lib/entities/generators/derivation.dart`
- Test: `test/generators/derivation_test.dart`

**Interfaces:**
- Consumes: nothing from earlier tasks.
- Produces:

```dart
const double neverFired = double.infinity;

class Derivation {
  final int height;
  final int width;
  final List<bool> values;            // solution, row-major, k = i * width + j
  final List<int> clues;              // 0..9 for every cell
  final List<bool> shown;
  final List<double> cellTime;        // time the cell was determined
  final List<int> derivedBy;          // clue index that determined the cell
  final List<double> fireTime;        // per clue index, neverFired if it never fired
  final List<List<int>> determined;   // per clue index, cells it determined

  static Derivation? solve(int height, int width, List<bool> values, List<int> clues,
      List<bool> shown, List<int> queueOrder);
  static List<int> computeClues(int height, int width, List<bool> values);
  List<int> neighbourhood(int k);     // 3x3 including k, in bounds, row-major order
  bool isValid();
  void renumberTimes();
}
```

`solve`: worklist seeded with the shown clues of `queueOrder` in that order. A clue fires when it has unknown neighbours and `black == clue` or `black + unknown == clue`, counting as black the known neighbours whose `values` is true. Firing times are 1.0, 2.0, … A fired clue determines all its unknown neighbours (`cellTime`, `derivedBy`, `determined`), then enqueues the not-yet-fired shown clues around each newly determined cell. Returns null if a cell stays unknown. It does not hide anything.

`isValid`: replay the fired clues in increasing `fireTime`. Each firing must satisfy the rule using only cells with `cellTime < fireTime`, its `determined` must be exactly its neighbours unknown at that time, and the implied colour must equal `values`. Also: every cell is determined; `shown[c]` iff `fireTime[c] != neverFired` iff `determined[c]` is non-empty.

`renumberTimes`: reassign firing times to 1.0, 2.0, … preserving their order, and update `cellTime`.

- [ ] **Step 1: Write the failing tests**

```dart
List<bool> image(int h, int w, int seed) {
  final r = Random(seed);
  return List.generate(h * w, (_) => r.nextBool());
}

test('solves an all-white board from its centre clue alone', () {
  final values = List.filled(9, false);
  final d = Derivation.solve(3, 3, values, Derivation.computeClues(3, 3, values),
      List.filled(9, true), [4, 0, 1, 2, 3, 5, 6, 7, 8])!;
  expect(d.isValid(), isTrue);
  expect(d.fireTime.where((t) => t != neverFired).length, 1);
});

test('returns null when the clues do not determine every cell', () {
  final values = [true, false, false, true];
  final shown = [false, false, false, false];
  expect(Derivation.solve(2, 2, values, Derivation.computeClues(2, 2, values), shown, [0, 1, 2, 3]), isNull);
});

test('a full solve of a random image is a valid trace', () {
  for (int seed = 1; seed <= 20; seed++) {
    final values = image(25, 25, seed);
    final d = Derivation.solve(25, 25, values, Derivation.computeClues(25, 25, values),
        List.filled(625, true), List.generate(625, (k) => k)..shuffle(Random(seed)));
    if (d != null) expect(d.isValid(), isTrue, reason: 'seed $seed');
  }
});

test('isValid rejects a trace whose firing order is broken', () {
  // take a valid 25x25 trace with at least two firings, swap the fireTime of the first and the last
  // firing (and their cells' cellTime), then expect isValid() to be false
});

test('renumberTimes keeps the trace valid', () {
  // valid 25x25 trace; scale every fireTime and cellTime by 1e-6; renumberTimes();
  // expect isValid() and fire times to be exactly 1.0..n
});
```

- [ ] **Step 2: Run them to see them fail**

Run: `flutter test test/generators/derivation_test.dart`
Expected: FAIL (`Derivation` not defined).

- [ ] **Step 3: Implement `Derivation` in `lib/entities/generators/derivation.dart`**

Use `ListQueue<int>` plus an `inQueue` flag list for the worklist.

- [ ] **Step 4: Run the tests**

Run: `flutter test test/generators/derivation_test.dart`
Expected: PASS.

- [ ] **Step 5: Commit**

Message: `feat: add simple-rule derivation trace for board generation`

---

### Task 5: Aggressive generator with the local removal check (variant T)

**Files:**
- Create: `lib/entities/generators/local_removal.dart`
- Create: `lib/entities/generators/aggressive_generator.dart`
- Test: `test/generators/aggressive_generator_test.dart`

**Interfaces:**
- Consumes: `Derivation`, `neverFired` (Task 4); `solvesWithSimpleRule`, `cluesMatchValues` (Task 3 helpers).
- Produces:

```dart
// local_removal.dart
bool tryRemoveLocally(Derivation d, int clue, int windowRadius);

// aggressive_generator.dart
const int defaultWindowRadius = 5;

class PreparedBoard {
  final Derivation derivation;        // unused clues already hidden
  final List<int> candidateOrder;     // shown clue indices, shuffled
}

class GeneratedBoard {
  final int height;
  final int width;
  final List<bool> values;
  final List<int> clues;
  final List<bool> shown;
  int get shownCount;
  List<List<Cell>> toCells();         // Cell(value:, clue:, shown:), state null
}

PreparedBoard prepareBoard(int height, int width, Random random);
GeneratedBoard minimizeLocally(PreparedBoard prepared, {int windowRadius = defaultWindowRadius});
GeneratedBoard generateAggressiveBoard(int height, int width, Random random,
    {int windowRadius = defaultWindowRadius});
```

`prepareBoard` consumes `random` in this order: `height * width` calls to `nextBool()` (row-major), then one shuffle of all cell indices for the solve queue; on a null solve it redraws both. It then hides never-fired clues and shuffles the shown clues into `candidateOrder`. `minimizeLocally` mutates `prepared.derivation`, calling `tryRemoveLocally` for each candidate still shown.

`tryRemoveLocally(d, c, R)` (spec, "Variant T"), on failure leaves `d` untouched:

```
tc = d.fireTime[c]
window = cells within Chebyshev distance R of c
known(x) = d.cellTime[x] < tc, or determined during this check
worklist over shown clues in the window except c, row-major:
  a clue fires as in Derivation.solve; record (clue, newly determined cells);
  lowBound = max(lowBound, cellTime of every neighbour known before tc that it looked at)
success iff every cell of d.determined[c] was determined during this check
commit (m firings, in order k = 1..m):
  if (tc - lowBound) / (m + 1) < 1e-9: d.renumberTimes() and rerun the check once
  time_k = lowBound + (tc - lowBound) * k / (m + 1)
  each re-derived cell leaves determined[former derivedBy]; derivedBy/cellTime updated
  fireTime and determined of each local firing replaced
  c: shown = false, fireTime = neverFired, determined = []
  every other clue whose determined became empty: shown = false, fireTime = neverFired
```

Use a per-cell stamp array kept on the side (one int per cell, a check counter) rather than allocating a list of size `height * width` per check.

- [ ] **Step 1: Write the failing tests**

```dart
const sizes = [[3, 3], [3, 4], [5, 5], [8, 8], [3, 12], [12, 3], [10, 20], [20, 10], [25, 25]];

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
  for (final s in [[50, 50], [100, 100]]) {
    for (int seed = 1; seed <= 3; seed++) {
      final prepared = prepareBoard(s[0], s[1], Random(seed));
      minimizeLocally(prepared);
      expect(prepared.derivation.isValid(), isTrue, reason: '${s[0]}x${s[1]} seed $seed');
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
```

- [ ] **Step 2: Run them to see them fail**

Run: `flutter test test/generators/aggressive_generator_test.dart`
Expected: FAIL (`generateAggressiveBoard` not defined).

- [ ] **Step 3: Implement `tryRemoveLocally` in `local_removal.dart`, then the generator in `aggressive_generator.dart`**

- [ ] **Step 4: Run the tests**

Run: `flutter test test/generators/`
Expected: PASS.

- [ ] **Step 5: Commit**

Message: `feat: add aggressive board generator with a local removal check`

---

### Task 6: Minimality and speed acceptance, window tuning

**Files:**
- Create: `test/generators/minimality_test.dart`
- Create: `test/generators/aggressive_generator_benchmark_test.dart`
- Modify (if tuning requires): `lib/entities/generators/aggressive_generator.dart` (`defaultWindowRadius`), `lib/entities/generators/local_removal.dart` (variant K)

**Interfaces:**
- Consumes: `prepareBoard`, `minimizeLocally`, `generateAggressiveBoard`, `defaultWindowRadius` (Task 5); `solvesWithSimpleRule` (Task 3).
- Produces: the final `defaultWindowRadius`; possibly `bool tryRemoveByCone(Derivation d, int clue, int windowRadius)` (spec, "Variant K"), tried by `minimizeLocally` after `tryRemoveLocally` fails.

- [ ] **Step 1: Write the minimality test**

```dart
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

test('25x25 boards are within 1.5 points of the exact greedy reference', () {
  double local = 0, reference = 0;
  for (int seed = 1; seed <= 40; seed++) {
    reference += referenceGreedyShownCount(prepareBoard(25, 25, Random(seed))) / 625;
    local += minimizeLocally(prepareBoard(25, 25, Random(seed))).shownCount / 625;
  }
  expect(local / 40, lessThanOrEqualTo(reference / 40 + 0.015));
});
```

- [ ] **Step 2: Write the benchmark test, skipped unless `MOSAIC_BENCH` is set**

`skip: Platform.environment['MOSAIC_BENCH'] == null`. It times `generateAggressiveBoard` with `Stopwatch`: 100x100 over seeds 1..11, 200x200 over seeds 1..5. It prints both medians and the mean shown ratio, and expects `median100 <= 500` ms and `median200 <= 5 * median100`.

- [ ] **Step 3: Measure**

Run: `flutter test test/generators/minimality_test.dart`, then `$env:MOSAIC_BENCH='1'; flutter test test/generators/aggressive_generator_benchmark_test.dart; Remove-Item Env:MOSAIC_BENCH`
Expected: both pass. Record the local and reference ratios and the medians.

- [ ] **Step 4: Tune if needed**

If either fails, measure `windowRadius` 4, 5 and 6 (temporarily passing it through the tests) and set `defaultWindowRadius` to the smallest value meeting both goals. If none meets the minimality goal, implement `tryRemoveByCone` per the spec and have `minimizeLocally` try it after `tryRemoveLocally` fails; re-run Task 5's tests too. If the goals are still not met, stop and report the measured numbers to the user; do not relax the goals or soundness.

- [ ] **Step 5: Run the whole generator suite**

Run: `flutter test test/generators/`
Expected: PASS (benchmark skipped).

- [ ] **Step 6: Commit**

Message: `test: add minimality and speed checks for the aggressive generator` (and `perf:`/`feat:` commits of their own for any tuning or variant K, separately)

---

### Task 7: Versioned seeds; new boards use the aggressive generator

**Files:**
- Modify: `lib/entities/board.dart` (fields, constructor at line 29, `Board.from`, `newGameDesc`)
- Modify: `lib/blocs/game/game_bloc.dart:69-100` (`_newGame`, `_importGame`), `:312-315` (`_exportSeed`)
- Test: `test/board_test.dart` (new group "seeds"; existing legacy tests)

**Interfaces:**
- Consumes: `generateAggressiveBoard`, `GeneratedBoard.toCells` (Task 5).
- Produces:
  - `static const int Board.latestGeneratorVersion = 2;`
  - `static const List<int> Board.generatorVersions = [1, 2];`
  - `final int generatorVersion;` and constructor parameter `int generatorVersion = latestGeneratorVersion`; `Board.from` copies it.
  - `String exportSeed()` → `'$height;$width;$seed;$generatorVersion'`.
  - `static Board? fromSeed(String text)` → an ungenerated `Board` or null. Parts: 3 (version 1) or 4 (version must be in `generatorVersions`). Every part must parse as an int, with height ≥ 3, width ≥ 3 and seed ≥ 0.
  - `newGameDesc`: version 1 → `_genV7(debugStreamSink)`; version 2 → `generateAggressiveBoard(height, width, _rand).toCells()` (no debug steps).
  - `GameBloc._newGame` gains `int generatorVersion = Board.latestGeneratorVersion`. `_importGame` uses `Board.fromSeed` and shows `ShowInvalidSeedSnackbar` on null. `_exportSeed` copies `board?.exportSeed() ?? ""`.

- [ ] **Step 1: Write the failing tests**

```dart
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
```

- [ ] **Step 2: Run them to see them fail**

Run: `flutter test test/board_test.dart --plain-name "seeds"`
Expected: FAIL (`exportSeed` not defined).

- [ ] **Step 3: Implement the `Board` changes, then the `GameBloc` wiring**

- [ ] **Step 4: Pin legacy tests to version 1**

In "legacy generator" (Task 3) and "Board should be complete and empty" (it passes `debugStreamSink`), construct boards with `generatorVersion: 1`.

- [ ] **Step 5: Run everything**

Run: `flutter test`
Expected: all tests pass (benchmark skipped).

- [ ] **Step 6: Commit**

Message: `feat: version seeds and generate new boards with the aggressive generator`
