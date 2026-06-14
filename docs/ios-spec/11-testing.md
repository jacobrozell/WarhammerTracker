# 11 — Testing

Mirrors the intent of `tests/` (Vitest unit + Playwright e2e) and the web's coverage focus
on pure logic (sanitize, store, CSV round-trip, tags, source-match, pipeline).

Framework: **Swift Testing** (`import Testing`, `@Test`, `#expect`, `#require`,
`@Suite`, parameterized `@Test(arguments:)`). XCTest only for the optional UI smoke target.

## 1. Strategy

The web app's logic is almost entirely pure functions, and we preserved that by putting all
algorithms in `Domain/` and `DataIO/` with **no SwiftData/SwiftUI imports**. Test those
directly — they need no `ModelContext`. Use a small set of SwiftData integration tests
(in-memory container) for store-style mutations and undo. Keep UI tests minimal.

```
MusterRollTests/            (Swift Testing)
  Domain/
    ModelCountTests.swift
    PipelineTests.swift
    ProgressTests.swift
    MembersTests.swift
    TagsTests.swift
    SourceMatchTests.swift
    FactionResolverTests.swift
    FactionCatalogueTests.swift   // integrity + contrast audit
  DataIO/
    CSVParserTests.swift
    ArmyImportTests.swift
    PaintImportTests.swift
    ExportTests.swift
    BackupSanitizerTests.swift
  Integration/                    // in-memory ModelContainer
    FilteringTests.swift
    UndoTests.swift
    AppendImportTests.swift
    SquadResizeTests.swift
  Support/
    Fixtures.swift
    SampleData.swift              // loads bundled sample CSVs
MusterRollUITests/                (XCUITest, optional)
  SmokeFlows.swift
```

## 2. Pure-logic tests (port the web test intent)

### ModelCount (`02 §4`)
Parameterized table — must match the JS regex semantics exactly:

| name | qty | expected |
|------|-----|----------|
| `Intercessors (5)` | 1 | 5 |
| `Clanrats (5)` | 2 | 10 |
| `Reclusians + Memorians (x3 + x2)` | 1 | 5 |
| `Lord-Vigilant` | 1 | 1 |
| `Lord-Vigilant` | 3 | 3 |
| `Squad ()` | 2 | 2 |  (no digits → qty)
| `Box (10) spare (2)` | 1 | 10 | (only first paren group counts)

### Pipeline / Progress (`02`)
- `stageProgress` across default pipeline (0, .125, …, 1).
- single-stage pipeline clamps denominator.
- unknown state → index 0.
- `next` at last stage → nil; unknown → nil.
- `progress` model-weighted: mixed-state armies; squads contributing per-member.
- `segments` ordering (pipeline order), pct sums ≈ 100, empty stages skipped.
- `advanceOneStep`: non-squad; squad default + members; the "clear override when it matches
  default" rule; `canAdvance` predicate.

### Members (`04`)
- effective state/notes inheritance.
- summary string ordering.
- state-filter & quick-view squad awareness.

### Tags / SourceMatch (`06`, `05`)
- `Tags.extract` over `#[\w-]+` (multiple tags, hyphens, none).
- `SourceMatch.matches` with `+`-split sources, substring both directions, empty unit source
  → false.

### FactionResolver / Catalogue (`07`)
- normalize aliases; composite vs flat resolution; fallback (unknown → 2-char + #888);
  override precedence; `getArmyPresentation` override honouring.
- **Catalogue integrity**: every `FactionDef` has non-empty label/crest (≤ 8 chars), a
  `safeColor`-valid hex, non-empty games. No duplicate composite keys.
- Contrast audit doesn't regress beyond a known baseline count of flagged accents.

## 3. CSV & backup tests (`08`)

- **CSVParser**: quoting, embedded commas/quotes/newlines, doubled quotes, BOM strip, CRLF,
  TSV & semicolon detection, blank-row filtering. Round-trip: `serialize(parse(x))`
  normalizes consistently.
- `normalizeQty`/`normalizeBool`/`normalizeState` edge cases incl. warnings.
- **Armies import**: grouping order, first-row game/faction, mismatched-later-row warning,
  member assignment via `squadGroupKey`, member-exceeds-size warning, invalid-member warning,
  crest/colour overrides + invalid-colour warning, unknown-faction warning, stats.
- **Paints import**: duplicate merge (sum qty, adopt notes, warning), blank-name skip, stats.
- **Export**: member fan-out (one row per member), spearhead Yes/No/"", header order, date
  stamp in filename.
- **Backup sanitizer** (security-critical): oversize → error; non-object JSON → error;
  unknown top-level key → error; over-cap armies/units/paints/members/stages → error; string
  clamping; `safeColor` on all colours; theme/sort/quickView enum filtering; empty-name
  drop. Round-trip a **real web backup** (use `muster-roll`-shaped fixture) → expected model
  graph. Verify `csv`↔`import` armySort mapping.

## 4. Integration tests (in-memory SwiftData)

Use `AppContainer.previewContainer()` or a fresh in-memory `ModelContainer` per test.

- **Filtering**: build a known collection; assert `visibleArmies` for combinations of
  game/faction/state/source/spearhead/quickView/tag/search and all sort modes.
- **Undo**: each undoable action (delete unit/army, state change, bulk advance) records and
  reverses correctly; order/sortIndex and members restored; 30-cap; non-undoable edits don't
  record.
- **Append import**: armies append merges same-named armies' units; paints append merges by
  lowercased name.
- **Squad resize**: qty/name changes resize members preserving low indices; disable clears.
- **Uniqueness**: duplicate army name rejected; duplicate paint name (case-insensitive)
  rejected on add and on edit-rename.

## 5. UI smoke (XCUITest, optional but recommended)

Mirror the Playwright e2e smoke: launch with the sample collection seeded; assert the two
tabs render, an army card shows a percentage, advancing a unit changes its state, switching
to Paint Rack shows paint cards, and the empty/filtered-empty states appear when expected.
Keep to a handful of high-value flows; rely on unit tests for logic depth.

## 6. Fixtures & sample data

- `Fixtures.swift`: `Army.fixture`, `Unit.fixture`, `Paint.fixture`, plus a `makeCollection()`
  returning a representative graph.
- `SampleData.swift`: loads the bundled `warhammer_armies.csv` / `warhammer_paint_inventory.csv`
  through the real import pipeline — this both exercises import and provides realistic data,
  and guards that the shipped samples stay importable (a regression net mirroring the web's
  demo-load test).

## 7. Coverage targets

- Domain + DataIO (pure logic): **high** coverage — these encode the app's correctness.
  Target ≥ 90% lines for `Domain/` and `DataIO/`, matching the web's emphasis on testing the
  logic core.
- Views: not coverage-gated; rely on previews + the UI smoke target.
- Wire into CI (`12 §CI`): run `swift test` / `xcodebuild test` on PRs.
