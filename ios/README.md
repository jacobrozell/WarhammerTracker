# The Muster Roll — iOS (scaffold)

A starter SwiftUI / SwiftData / Swift Testing project implementing **Milestone 1
(Foundation)** of [`docs/ios-spec/`](../docs/ios-spec/). It compiles, launches to the
two-tab shell with empty states, and ships the full pure-logic core (models, pipeline,
progress, members, tags, source-match, faction catalogue) with unit tests.

This is a **foundation**, not the finished app. Milestones **M1 (Foundation)** and
**M5 (Import/Export/Backup/Demo)** are implemented; M2–M4, M6–M7 (full Armies/Paint UI,
filters, settings, undo) are specced but not yet built — see
[`docs/ios-spec/12-roadmap-acceptance.md`](../docs/ios-spec/12-roadmap-acceptance.md).

## Generating the Xcode project

The `.xcodeproj` is **not** committed (it's a fragile generated artefact). Generate it with
[XcodeGen](https://github.com/yonsson/XcodeGen):

```bash
brew install xcodegen
cd ios
xcodegen generate
open MusterRoll.xcodeproj
```

Requirements: **Xcode 16+** (Swift 6, iOS 18 SDK).

## Running tests

```bash
cd ios
xcodegen generate
xcodebuild test -project MusterRoll.xcodeproj -scheme MusterRoll \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

## Layout

```
MusterRoll/
  App/            MusterRollApp, AppContainer, RootView
  Models/         SwiftData @Model classes + value types
  Domain/         pure logic (no SwiftData/SwiftUI imports) + faction catalogue
  Features/       Armies & Paints screens (M1: empty-state shells)
  DesignSystem/   colour tokens, Color(hex:)
MusterRollTests/  Swift Testing suites
```

## What's implemented (M1)

- `Army`, `Unit`, `SquadMember`, `Paint`, `AppConfiguration` SwiftData models (CloudKit-ready
  shape per `01-data-model.md §9`).
- `PipelineStage`, `FactionPresetOverride` value types; `safeColor`; `Color(hex:)`; `Limits`.
- `ModelCount`, `Pipeline` (progress / segments / advance), `Members`, `Tags`, `SourceMatch`.
- Full faction catalogue (`FactionDefs`) + `FactionResolver` (alias normalize, composite/flat
  resolution, fallback, override precedence).
- `AppContainer` (on-disk + in-memory preview), singleton `AppConfiguration`, theme applied at
  root.
- Two-tab `RootView` with Armies / Paint Rack empty-state shells.
- Swift Testing suites for the pure logic.

## What's implemented (M5)

- `CSV` parser/writer (RFC-4180 quoting, BOM, CRLF, TSV/semicolon detection); `HeaderMap`
  and field normalizers.
- Armies + Paints CSV import (grouping, squad members, dup merge, warnings) and export.
- JSON full backup: web-compatible `Snapshot` DTOs, `BackupSanitizer` (size/strict-keys/cap/
  clamp/`safeColor`), `BackupCodec` export + restore.
- `CollectionStore` (replace/append/clear) builds models from drafts.
- `DemoLoader` loads the bundled `Resources/*.csv` through the real import pipeline.
- A minimal **Data** toolbar menu on both tabs: import (replace/append), export CSV, full
  backup, restore, sample data, clear all.
- Swift Testing suites for CSV, import, backup sanitizer, and apply.

Each source file cites the web module it mirrors.
