# 12 — Build Order, Acceptance Criteria & Definition of Done

Mirrors the spirit of `todo.md`. Scope is **full parity** (not phased delivery), but a
sensible **build order** de-risks the work. Each milestone has acceptance criteria the
implementer can self-check.

## Build order (recommended)

The order minimizes rework: pure logic and the data model first (everything depends on them),
then the two main screens, then the cross-cutting systems, then polish.

### M1 — Foundation
- Xcode project, iOS 18 target, Swift 6, folder layout (`00 §2`).
- SwiftData models + value types + `Limits` + `safeColor` + `Color(hex:)` (`01`, `10 §1`).
- `AppContainer` (on-disk + preview/in-memory), singleton `AppConfiguration`, theme applied
  at root (`00 §5`, `09 §2`).
- Pure `Domain`: `ModelCount`, `Pipeline`, `Members`, `Tags`, `SourceMatch`, faction
  catalogue + resolver (`02`, `04 §2`, `06 §7`, `05 §6.1`, `07`).
- **Acceptance:** app launches to empty Armies/Paint tabs; all M1 unit tests pass (`11 §2`).

### M2 — Armies core
- Armies list, army card, unit rows, stats tiles, collection + army meters (`03`).
- Inline edit (name/source/qty/state/spearhead/notes), add/rename/delete army, add/duplicate/
  move/delete unit (`03 §6–7`).
- Per-row and per-army advance; merge duplicates (`03 §9–10`).
- Empty + filtered-empty states (`03 §2`).
- **Acceptance:** can build a collection by hand; meters and stats reflect model-weighted
  progress; advancing a unit moves its state and updates progress.

### M3 — Filters, search, sort, squad tracking
- Filters bar, quick views, tags, search, sort, persistence (`06`).
- Per-model squad tracking: enable/disable, member rows, resize, summary, advance (`04`).
- Faction filter dots + compaction at > 8 factions (`06 §8`).
- **Acceptance:** every filter/sort/quick-view/tag behaves per `06`; squad tracking round-trips
  and contributes correctly to progress/filters.

### M4 — Paint Rack
- Paint grid, CRUD, type/brand/stock filters, search, scoped stats (`05`).
- Source ↔ Armies linking with fuzzy match + tab switch (`05 §6`).
- Empty + filtered-empty states.
- **Acceptance:** paints CRUD works; tapping a paint source filters the Armies tab.

### M5 — Import / export / backup / demo
- CSV parser/writer; armies + paints import (replace/append) with results sheet; CSV export +
  templates (`08 §1–6`).
- JSON full backup + sanitized restore (`08 §7`).
- Bundled sample CSVs + "Sample data" loader (`08 §8`).
- **Acceptance:** the repo's `warhammer_armies.csv` / `warhammer_paint_inventory.csv` import
  cleanly; export → re-import round-trips; a web JSON backup restores; oversized/garbage files
  are rejected with clear messages.

### M6 — Settings, theming, undo, polish
- Settings sheet: theme picker, global pipeline editor, faction overrides editor, data
  section (`09 §8`, `07 §5–6`).
- Undo service wired to toolbar + system gesture; backup reminder; toasts (`09 §3–6`).
- Design-system pass, Dynamic Type, VoiceOver, Reduce Motion, iPad layout (`10`).
- **Acceptance:** theme cycles and persists; undo reverses deletes/state/bulk-advance; full
  accessibility pass at large Dynamic Type with VoiceOver.

### M7 — Test & CI hardening
- Complete the test suites (`11`); set up CI to run them (`§CI`).
- **Acceptance:** coverage targets met; CI green on PR.

## Feature parity checklist

Tick when the iOS app matches the web behaviour. Grouped by web `todo.md` themes.

**Armies**
- [ ] Inline edit unit name/qty/source/state/notes; spearhead toggle
- [ ] New / rename / delete army; add-unit form
- [ ] Duplicate row; move unit between armies; merge duplicates
- [ ] Per-row advance; advance all in army; advance all visible
- [ ] Model-weighted collection/army progress + stacked meter + legend
- [ ] Stats tiles incl. Based/Done split, scoped `(filtered)` labels
- [ ] Collapse/expand armies (persisted); lazy collapsed bodies
- [ ] Per-model squad tracking (enable/disable, member state/notes, summary, resize)

**Filters / views**
- [ ] Game + Faction AND filters; faction dots; >8 compaction
- [ ] Quick views: All / Backlog / WIP / Table-ready
- [ ] State / Source filters; Spearhead-only; Tag filter (`#tag`)
- [ ] Sort armies (import/name/least-complete); sort units (name/state)
- [ ] Debounced search across unit/source/state/notes/member/army
- [ ] Persist + restore all filter/sort prefs
- [ ] Filtered-empty state with Clear filters

**Paints**
- [ ] Card grid; add/edit/delete; running-low flag + filter
- [ ] Type/brand/stock filters; debounced search; scoped stats
- [ ] Source ↔ unit count + click-through to Armies tab

**Pipelines & factions**
- [ ] Default 9-stage pipeline; global custom pipeline editor
- [ ] Per-army pipeline (use-global vs custom)
- [ ] Faction crest/colour catalogue (all games ported)
- [ ] Faction overrides editor; per-army theme reset (◐)

**Import / export / data**
- [ ] Armies CSV import (replace/append) + warnings + results sheet
- [ ] Paints CSV import (replace/append, dup merge)
- [ ] CSV export (armies w/ members + crest/colour; paints); templates
- [ ] JSON full backup export; sanitized restore (web-compatible v3)
- [ ] Sample data loader; Clear all data
- [ ] Size caps + row/string caps (security)

**Cross-cutting**
- [ ] Theme dark/light/system (persisted)
- [ ] Undo (delete unit/army, state change, bulk advance), 30 deep
- [ ] Backup reminder after 14 days
- [ ] Toasts for discrete actions/errors
- [ ] Empty states with primary actions on both tabs

**Accessibility / platform**
- [ ] Dynamic Type (incl. accessibility sizes)
- [ ] VoiceOver labels on all controls; meter value summaries
- [ ] Reduce Motion; Increase Contrast; Bold Text
- [ ] iPhone + iPad layouts; landscape; safe areas; ≥44pt targets

## Intentionally dropped (no iOS equivalent)

From the web but **not** ported (documented in `README.md` non-goals):
- PWA install banner, service worker, multi-tab storage merge/warning, localStorage quota
  warning, `/` keyboard shortcut, URL `#paints` hash, print stylesheet.
- Web backlog items not implemented anywhere: unit photos/points/loadout/codex version,
  list virtualization (native `List` covers it), cloud sync (designed-for, see `01 §9`).

## Definition of done (per feature)

A feature is done when:
1. Behaviour matches the cited web module (or the spec explicitly diverges with a reason).
2. It has unit/integration tests where logic exists (`11`), and they pass.
3. It works under Dynamic Type + VoiceOver and respects the theme.
4. It has an empty/error path where applicable.
5. No data-integrity regressions (uniqueness, order/sortIndex, member resize, cascade
   deletes hold).

## CI

- Run `xcodebuild test` (or `swift test` for the logic package, if you split `Domain`/`DataIO`
  into a local Swift package — recommended for fast, simulator-free logic tests) on PRs.
- Lint with SwiftFormat/SwiftLint (optional) for consistency.
- Mirror the repo's existing GitHub Actions setup style (`.github/workflows/`); add an
  iOS workflow rather than replacing the web one.

## Open items to flag to the product owner

- App icon / branding artwork (placeholder for v1).
- Custom-font licensing if pursuing design-system strategy B (`10 §2`).
- Whether Settings is a toolbar-gear sheet or a third tab (spec assumes sheet).
- Future: enable CloudKit sync (model is ready, `01 §9`).
