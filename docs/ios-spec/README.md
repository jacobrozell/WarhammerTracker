# The Muster Roll — iOS App Specification

This folder is a **complete, build-ready specification** for a native iOS port of
_The Muster Roll_ (the browser app in this repository). It is written to be handed
to an implementation agent or engineer with no further clarification required.

The web app is the **canonical reference**. Where this spec is silent on a behaviour,
the corresponding JavaScript module under `js/` is the source of truth. Each spec
file cites the web modules it mirrors so the implementer can read the original logic.

---

## What we are building

A native iPhone/iPad app that mirrors the web tracker: a personal Warhammer hobby
catalogue with two domains —

- **Armies** — units grouped into armies, each unit moving through a painting
  pipeline, with model-count maths, spearhead flags, `#tag` notes, and optional
  per-model ("squad") tracking.
- **Paint Rack** — a paint/inventory list with type, brand, source, quantity, and
  a running-low flag.

Plus the cross-cutting systems: model-weighted progress meters, a customizable
painting pipeline (global and per-army), a faction crest/colour preset catalogue
across eight game systems, filters/search/sort, undo, theming, CSV import/export,
and JSON backup/restore.

## Decisions baked into this spec

| Area | Decision |
|------|----------|
| **Scope** | **Full feature parity** with the web app. Every web feature is specced. |
| **UI** | **SwiftUI**, targeting **iOS 18.0** minimum. |
| **Persistence** | **SwiftData** is the source of truth (replaces `localStorage`). |
| **Interop** | Keep **CSV import/export** and **JSON backup/restore** for parity and to reuse the repo's sample files. |
| **Sync** | **Local-only** for v1. The model layer is designed to be CloudKit-ready (see `01-data-model.md` §CloudKit readiness) but CloudKit is **not** enabled in v1. |
| **Testing** | **Swift Testing** (`import Testing`, `@Test`, `#expect`) for unit tests; XCTest only where UI testing requires it. |
| **Concurrency** | Swift 6 language mode, strict concurrency. SwiftData work on the `@MainActor` `ModelContext` for v1 (collections are small; see limits). |

## Non-goals for v1

- iCloud / cross-device sync (designed-for, not shipped).
- List virtualization / incremental DOM (the web backlog item) — `List` handles this natively.
- Photos, points values, loadouts, codex versions (web backlog, not implemented there either).
- The web "PWA install", "service worker", and "multi-tab storage merge" behaviours have no iOS equivalent and are intentionally dropped.

---

## How to read this spec

Read in order. Each file is self-contained but assumes the data model from `01`.

| File | Topic | Mirrors (web) |
|------|-------|---------------|
| [`00-architecture.md`](00-architecture.md) | App structure, navigation, module layout, state management | `js/app.js`, `js/render/` |
| [`01-data-model.md`](01-data-model.md) | SwiftData models, value types, derived properties, limits, migration | `js/core/constants.js`, `store.js`, `members.js`, `sanitize.js` |
| [`02-pipeline-progress.md`](02-pipeline-progress.md) | Pipeline stages, advance logic, model-weighted progress, segments | `js/core/pipeline.js`, `members.js` |
| [`03-armies.md`](03-armies.md) | Armies tab: list, army cards, unit rows, CRUD, stats, meter | `js/render/armies.js` |
| [`04-squad-tracking.md`](04-squad-tracking.md) | Per-model squad tracking | `js/core/members.js`, parts of `render/armies.js` |
| [`05-paints.md`](05-paints.md) | Paint Rack tab: cards, CRUD, filters, source linking, stats | `js/render/paints.js`, `core/source-match.js` |
| [`06-filters-search-sort.md`](06-filters-search-sort.md) | Filters, quick views, tags, search, sort, persistence | `js/render/armies.js`, `core/tags.js` |
| [`07-factions-presets.md`](07-factions-presets.md) | Faction catalogue, crest/colour resolution, overrides editor | `js/data/factions/` |
| [`08-import-export.md`](08-import-export.md) | CSV schema + parsing, import flow, export, JSON backup/restore, demo data | `js/data/csv.js`, `import/`, `data/export.js`, `data/sanitize.js`, `data/demo.js` |
| [`09-settings-theming-persistence.md`](09-settings-theming-persistence.md) | Settings model, theme, persistence, undo, backup reminder, storage limits | `js/ui/theme.js`, `core/store.js`, `ui/backup-reminder.js` |
| [`10-design-system.md`](10-design-system.md) | Design tokens, colours, typography, components, accessibility | `css/tokens.css`, `css/app.css` |
| [`11-testing.md`](11-testing.md) | Swift Testing plan, fixtures, coverage targets | `tests/` |
| [`12-roadmap-acceptance.md`](12-roadmap-acceptance.md) | Build order, acceptance criteria, definition of done | `todo.md` |

## Glossary

- **Army** — a named list grouping unit entries. Carries `game` + `faction`, an optional custom pipeline, and theme overrides.
- **Unit (entry)** — one row in an army. Has a name, quantity, source, pipeline state, optional spearhead flag, notes, and optional squad members. One entry can represent many physical models.
- **Model count** — the estimated number of physical models an entry represents: `Qty × (sum of numbers in parentheses in the unit name, or 1)`. E.g. `Clanrats (5)` at Qty 2 = 10 models.
- **Squad member** — a per-model override within a multi-model unit, allowing each model its own state/notes.
- **Pipeline / stage / state** — the ordered painting workflow (default 9 stages, `Unassembled` → `Done`). A unit's "state" is its current stage.
- **Spearhead** — a boolean tag (AoS "Spearhead" box sets); shown only for armies whose entries opt in. `nil` means "not applicable to this army/game".
- **Faction preset** — a crest abbreviation + accent colour resolved from `game` + `faction`, drawn from a built-in catalogue, overridable by the user.
- **Source** — free text describing where a unit/paint came from (box name, kit, gift). Used to link paints ↔ units.
- **Quick view** — a saved filter preset over states: All / Backlog / WIP / Table-ready.
