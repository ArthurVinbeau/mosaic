# Aggressive board generator (v2): design

Date: 2026-12-14. Status: awaiting approval.

## Intent

Boards should have the character of the *aggressive* mode of Simon Tatham's `mosaic.c`
(`puzzles/mosaic.c`, `hide_clues` with `params->aggressive`): a uniformly random image, clue values
spread over the mid range with few free 0s and 9s, clues scattered in small islands, and every
remaining clue necessary. The app must produce such boards at 100x100 (the typical size the author
wants to play) on a phone, without the user waiting long.

The current generator (`Board._genV7`, `lib/entities/board.dart`) cannot get there: it builds the image
in same-colour 3x3 patches, so boards are blocky, rich in 0/9 and their clues form one continuous mass.

Reference measurements (25x25, port of the C aggressive mode vs current generator with the index fix):

| | current | C aggressive |
|---|---|---|
| shown clues | 40% | 43.5% |
| 0/9 among shown clues | 10% | 1.5% |
| clues per 8-connected island | 236 | 20 |
| same colour on orthogonal neighbours | 65% | 51% |

The C pipeline itself does not scale: at 100x100 a uniform image is solvable on the first draw
(~20 ms), but greedy removal re-solves the whole board ~6,400 times (2–3 min on a desktop with a naive
solver).

## Goals

1. A new generator, version 2, reproducing the C aggressive pipeline: uniform image, all clues, redraw
   until solvable, hide unused clues, then greedy removal in random order.
2. Every generated board is solvable from its shown clues with the simple rule alone (a clue whose
   unknown neighbours must all be black, or all white). This must hold by construction, not by chance.
3. Minimality close to the C: on 25x25 boards, the mean shown-clue ratio is at most 1.5 percentage
   points above an exact greedy reference (global re-solve for every candidate) run on the same images.
4. Speed: median generation time for 100x100 at most 500 ms under `flutter test` on the development
   machine, and at most 2 s on a mid-range phone (checked by hand by the author). Time grows roughly
   linearly with the number of cells (200x200 within ~5x the 100x100 time).
5. Deterministic: the same `(height, width, seed, version)` always yields the same board.
6. Any size the app accepts works, from the 3x4 theme preview to non-square boards (height < width
   and height > width).

## Non-goals

- Harder deduction techniques (pairs of overlapping clues, trial and error). Difficulty stays at the
  simple rule, as in the C.
- Changing the save format, or fixing the seed being lost when a saved game is restored
  (`Board.fromString` draws a new random seed).
- Debug generation steps (`BoardGenerationStep`) for version 2. They stay for version 1 only.
- Removing `_genV7`: it stays as version 1 for imported legacy seeds.

## Anti-goals

- A board with several solutions, or one that needs more than the simple rule: a failure however fast.
- Generation on the UI thread: it stays in the `compute` isolate (`GameBloc._newGame`).
- A legacy seed (`height;width;seed`) producing a different image than before.

## Constraints

- The generator is pure Dart (no Flutter import, no logger) so it runs in the isolate and can be
  benchmarked outside Flutter.
- Determinism forbids iteration over hash-ordered collections whose order depends on hash codes;
  use index lists and arrays.
- `flutter test` runs on the development machine since the dependency bump on master. There is no CI
  running tests; the release workflow only deploys.
- Repo comment policy: no comments explaining why; rationale lives in commits and PRs.

## Approaches

1. **C aggressive with a local removal check** (chosen). Same pipeline as the C, but each removal is
   validated by a bounded local propagation that is sound, instead of a global re-solve.
   Closest to the C's character (global removal, no seams), comparable to it on small boards.
   Cost: the most delicate bookkeeping; a local check may miss long detours, leaving a few extra clues.
2. **Region by region.** Generate and minimise blocks (e.g. 10x10) in sequence, each solvable given the
   previous ones. Sound by induction, linear, simple; but clues of a block cannot help earlier blocks,
   so more clues along borders and a visible direction of solving. Not picked: drifts from the C.
3. **C as is with an optimised solver.** Dropped: even a 10x faster solver leaves ~6,400 full solves,
   about 20 s on a desktop.

## Design

### Representation

Flat arrays indexed by `k = i * width + j`: `value` (bool), `clue` (0–9), `shown` (bool). Neighbour
offsets are computed on the fly or precomputed per cell; the 3x3 neighbourhood includes the cell itself.

### Pipeline

1. **Image**: `value[k] = random.nextBool()` in row-major order, from `Random(seed)`.
2. **Clues**: `clue[k]` = number of black cells in the 3x3 neighbourhood of `k`.
3. **Initial solve with trace**: worklist propagation of the simple rule over all clues, initial queue
   in shuffled order. When a clue fires (the rule applies and it determines at least one cell), record
   its firing time (a strictly increasing stamp), the set `D` of cells it determined, and for each such
   cell `derivedBy` and `time`. A clue fires at most once: when it fires, all its unknown neighbours
   become known. If some cell stays unknown, draw a new image from the same `Random` and restart.
4. **Hide unused clues**: every clue that never fired is hidden.
5. **Greedy removal**: shuffle the fired clues; for each candidate `c` still shown, run the removal
   check (below); on success hide `c` and commit the new derivation, otherwise keep `c`.
   Whenever a clue's `D` becomes empty, hide it: it no longer contributes to the derivation.
6. **Output**: `List<List<Cell>>` with `value`, `clue` and `shown` set, `state` null, as today.

### Removal check

Invariant: the trace is a valid derivation, i.e. replaying firings in time order with the simple rule
determines every cell, and each firing only relies on cells known strictly before it. The removal check
for `c` must keep this invariant without `c`. Two sound variants are allowed; the builder may use either
or try T then K (a disjunction of sound checks is sound).

- **Variant T (time-based).** Known cells: those with `time < time(c)`. Run worklist propagation with
  the shown clues inside a window `W` (cells within Chebyshev distance `R` of `c`), excluding `c`.
  Success iff every cell of `D(c)` gets determined. Commit: the newly determined cells and the clues that
  fired locally get times inside the gap just before `time(c)`, in propagation order; each re-derived
  cell leaves the `D` of its former `derivedBy`. Valid because every new firing relies only on cells
  known before `time(c)` or derived earlier in the same local run, and times only move earlier.
- **Variant K (dependency cone).** Cone of `c`: `D(c)`, plus, transitively, the `D` of every later
  firing that relied on a cone cell, i.e. whose neighbourhood contained a cone cell known before it
  fired. Firings outside `W` are not inspected: a firing inside `W` whose neighbourhood contained a cell
  outside `W` with `time(c) < time < its own time` is treated as relying on the cone. If any cone firing
  determined a cell outside `W`, fail. Otherwise known cells are all non-cone cells; propagate with the
  shown clues in `W` except `c`; success iff every cone cell is determined. Commit: drop the cone
  firings, append the new local firings after the latest time, hide cone clues that no longer fire.

Variant T needs order-maintained times (e.g. doubles with midpoint insertion and a full renumbering
when a gap gets too small); variant K only needs a counter.

### Seeds and versioning

- `Board` gets an `int generatorVersion`, default the latest (2). `newGameDesc` dispatches on it:
  1 → `_genV7`, 2 → the new generator. `Board.from` copies it.
- Export (`GameBloc._exportSeed`): `height;width;seed;version`.
- Import (`GameBloc._importGame`): 3 parts → version 1; 4 parts → version from the 4th part, which must
  be a known version; anything else shows the invalid-seed snackbar as today.

### Shared fixes shipped with this work

- **Description compression** (`newGameDesc`, `lib/entities/board.dart:157-162`): when `spaceCount`
  reaches `'z'`, the current hidden cell is dropped, so a run of 27+ hidden cells shifts every later
  clue after save/load (seen on 3 of 10 100x100 boards). Count the current cell after emitting `'z'`,
  as `mosaic.c` does. Affects version 2 boards too.
- **Version 1 index bug** (`_genV7`, `lib/entities/board.dart:309`): `list[e.j][e.j]` must be
  `list[e.i][e.j]`. Today ~6% of boards above 25 cells have several solutions and boards with
  `width > height` crash 8–10% of the time. Legacy seeds keep their image; only which clues are hidden
  changes for the affected seeds.
- **Flaky round-trip test** (`test/board_test.dart`, "board from string should be the same"): it
  recomputes `error` only for mutated cells while `Board.fromString` recomputes it for all shown cells.
  Recompute for every shown cell in the test.

### Code layout

- `lib/entities/generators/aggressive_generator.dart`: version 2, pure Dart, entry point taking
  `height`, `width` and a `Random`, returning the cells.
- `_genV7` stays in `board.dart`.

### Testing and measurement

- Invariants over fixed seeds and sizes (3x3, 3x4, 5x5, 8x8, 10x20, 20x10, 25x25, 100x100): clues match
  the image; an independent simple-rule solver written in the test solves the board; same seed → same
  board; no exception.
- Minimality acceptance (goal 3): exact greedy reference implemented in the test, 25x25, fixed seeds.
  The reference runs on the same image, the same hidden-unused set and the same candidate order as the
  generator, and differs only in the removal check (global re-solve). The generator therefore takes its
  removal check as a parameter, defaulting to the local one.
- Speed (goal 4): a benchmark test reporting median time per size, not part of the default run
  (tagged or skipped by default).
- Version dispatch and seed import/export, including 3-part legacy seeds and an unknown version.
- Description round-trip with a run of 27+ hidden cells.

## Left to the builder

- Variant T, K or both, and the window radius `R` (start around 4–6), chosen by measurement against
  goals 3 and 4. Soundness is not negotiable; if no setting meets both goals, stop and report the
  numbers instead of loosening goal 2.
- Worklist details, initial solve order beyond "shuffled", time representation for variant T.
- Benchmark harness shape and how it is excluded from the default test run.

## Calls made by Claude, to confirm

- Seed format `height;width;seed;version` with legacy 3-part seeds mapped to version 1.
- Version 2 is used for every new board, including the theme preview.
- The three shared fixes above ship with this work, each in its own commit.
- Clues whose `D` becomes empty are hidden immediately (more minimal than the C, which would keep them
  if their turn had passed).
