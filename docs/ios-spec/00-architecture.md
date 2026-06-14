# 00 — Architecture

Mirrors: `js/app.js`, `js/render/index.js`, the overall module layout under `js/`.

## 1. Platform & toolchain

- **Language:** Swift 6 (strict concurrency, complete checking).
- **UI:** SwiftUI only. No UIKit except where unavoidable (document pickers, share sheet — both have SwiftUI wrappers, prefer `.fileImporter` / `.fileExporter` / `ShareLink`).
- **Persistence:** SwiftData (`import SwiftData`).
- **Min target:** iOS 18.0. Devices: iPhone and iPad (universal). Support portrait + landscape; size classes drive layout (see `10-design-system.md`).
- **Testing:** Swift Testing for logic; XCUITest target optional for smoke flows.
- **No third-party dependencies.** Everything ships in the standard library + Apple frameworks.

## 2. Module / target layout

Single app target plus two test targets. Organize source into folders (Swift has no
enforced module boundaries here, but keep this structure for parity with the web `js/` tree):

```
MusterRoll/
  App/
    MusterRollApp.swift          // @main, ModelContainer setup, root scene
    RootView.swift               // TabView host (Armies / Paint Rack)
    AppContainer.swift           // ModelContainer factory + seeding hooks
  Models/                        // SwiftData @Model classes + value types  → 01
    Army.swift
    Unit.swift
    SquadMember.swift
    Paint.swift
    AppConfiguration.swift
    PipelineStage.swift          // value struct
    FactionPresetOverride.swift  // value struct
  Domain/                        // pure logic, no SwiftData/SwiftUI imports  → 02, 07
    Pipeline.swift               // progress, advance, segments
    ModelCount.swift             // parentheses maths
    Members.swift                // effective state/notes, summaries
    Tags.swift                   // #tag extraction
    Factions/                    // preset catalogue + resolution  → 07
      FactionDefs.swift
      FactionResolver.swift
      SupportedGames.swift
    SourceMatch.swift            // fuzzy paint↔source matching
    Limits.swift                 // size/row caps
  Features/
    Armies/                      // → 03, 04, 06
      ArmiesScreen.swift
      ArmyCard.swift
      UnitRow.swift
      SquadMemberRow.swift
      ArmyStatsHeader.swift
      ProgressMeter.swift
      ArmyFiltersBar.swift
      AddEditUnitSheet.swift
      AddArmySheet.swift
      MoveUnitSheet.swift
    Paints/                      // → 05
      PaintRackScreen.swift
      PaintCard.swift
      PaintFiltersBar.swift
      AddEditPaintSheet.swift
    Settings/                    // → 07, 09
      PipelineEditorSheet.swift
      ArmyPipelineEditorSheet.swift
      FactionOverridesSheet.swift
      ThemePicker.swift
      DataManagementSection.swift   // import/export/backup/clear/demo
  DataIO/                        // → 08
    CSV/
      CSVParser.swift
      CSVWriter.swift
      ArmyCSV.swift              // import + export
      PaintCSV.swift
      CSVSchema.swift
    Backup/
      Snapshot.swift             // Codable DTOs
      BackupCodec.swift          // encode/decode/sanitize
      Sanitizer.swift
    Demo/
      DemoLoader.swift
    Resources/
      warhammer_armies.csv       // copied from repo root
      warhammer_paint_inventory.csv
  DesignSystem/                  // → 10
    Theme.swift                  // ColorScheme override + tokens
    Tokens.swift                 // colours, spacing, radii, type scale
    Components/                  // Chip, Tile, StateBadge, Crest, Swatch…
  Support/
    UndoManagerService.swift     // → 09
    Toast.swift
MusterRollTests/                 // Swift Testing
MusterRollUITests/               // XCUITest (optional)
```

## 3. State management pattern

Use the **modern SwiftData + Observation** pattern. There is no Redux-style central
store like the web `store.js`; SwiftData's `ModelContext` plays that role.

- **Source of truth:** the `ModelContainer` / `ModelContext`, injected via
  `.modelContainer(_:)` at the scene root and read with `@Environment(\.modelContext)`.
- **Reading lists:** views use `@Query` with sort/filter descriptors where practical.
  Complex derived/filtered lists (army filtering, model-weighted progress) are computed
  in pure `Domain` functions over fetched arrays — do **not** try to express all of the
  web's filtering in `#Predicate`. Fetch the armies, then filter/sort in Swift. The
  data set is bounded (see Limits), so in-memory filtering is acceptable and matches the
  web app's approach.
- **App-wide config:** a single `AppConfiguration` SwiftData row (theme, global pipeline,
  faction overrides, filter prefs, `lastBackupAt`). Access via a tiny helper that fetches
  or creates the singleton (see `09`). Ephemeral, non-persisted UI state (current search
  text, transient sheet presentation) lives in `@State` on the relevant view.
- **Services:** `UndoManagerService` and `Toast` are `@Observable` classes created at the
  root and passed through the environment.

### Why not a global `@Observable` store?

The web app needs a hand-rolled store because the browser has no reactive DB. SwiftData
already gives us observation, persistence, and change propagation. Re-implementing a
central store on top would be redundant. Keep mutations as methods on the model classes
or small `@MainActor` service functions that take a `ModelContext`.

## 4. Navigation structure

Mirror the web's two top tabs.

```
RootView: TabView(selection:)
 ├── Tab "Armies"  (systemImage: "shield.lefthalf.filled")  → NavigationStack { ArmiesScreen }
 └── Tab "Paint Rack" (systemImage: "paintpalette")          → NavigationStack { PaintRackScreen }
```

- Tab labels show counts when non-empty, mirroring `updateTabBadges()` in `app.js`:
  `Armies (N units)`, `Paint Rack (N paints)`. Use the tab title + a count, or a
  `.badge(count)` on the tab.
- Each tab owns its own `NavigationStack`. v1 has no deep navigation push (everything is
  one screen + modal sheets), but the stack is in place for future drill-down.
- **Deep link / state restoration:** the web app syncs `#paints` to the URL hash. iOS
  equivalent: persist the selected tab in `@SceneStorage("selectedTab")` so it restores.
- Modal flows (add/edit unit, add army, move unit, pipeline editor, faction overrides,
  add/edit paint, import results) are SwiftUI **sheets** with `.presentationDetents` where
  a compact form suits a medium detent.

## 5. App entry & container setup

`MusterRollApp` (`@main`):

1. Build a `ModelContainer` for the schema `[Army.self, Unit.self, SquadMember.self,
   Paint.self, AppConfiguration.self]`. (Value types `PipelineStage`,
   `FactionPresetOverride` are `Codable` and stored inline — not part of the schema.)
2. On first launch (empty store), **do not** auto-seed demo data; show empty states
   (matches web: empty until the user imports or taps Sample data). Ensure exactly one
   `AppConfiguration` row exists (create if missing).
3. Apply the resolved theme as a `.preferredColorScheme` at the root (see `09`/`10`).
4. Inject `UndoManagerService` and `Toast` into the environment.

```swift
@main
struct MusterRollApp: App {
    let container: ModelContainer
    @State private var undo = UndoManagerService()
    @State private var toast = ToastCenter()

    init() {
        container = AppContainer.make()   // throws → fatalError with diagnostic in v1
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(undo)
                .environment(toast)
                .modelContainer(container)
        }
    }
}
```

`AppContainer.make()` configures the store (on-disk, not in-memory) and runs the
"ensure singleton config" step. A separate `AppContainer.previewContainer()` returns an
in-memory container seeded with demo data for SwiftUI previews and tests.

## 6. Rendering / refresh model

The web app manually calls `renderArmyDomain()` / `renderPaints()` after every mutation.
On iOS this is **automatic**: SwiftData `@Query` results and `@Observable` config drive
view updates. Implementers must NOT port the manual re-render calls — they are an artefact
of the DOM. The mental mapping is:

| Web | iOS |
|-----|-----|
| `store.js` mutation → `persist()` → `notify()` → `renderX()` | mutate `@Model` / context → autosave → `@Query`/observation refreshes views |
| `subscribe()` callbacks in `app.js` | implicit via Observation |
| `localStorage` | SwiftData store file |
| `Ctrl+Z` / Undo button | `UndoManagerService` + shake/Edit-menu undo (`09`) |
| Save toast ("Saved locally") | optional; SwiftData autosaves. Show toast only on explicit actions (import, export, clear). |

## 7. Concurrency

- SwiftData `ModelContext` operations run on the `@MainActor` in v1. Collections are
  capped (≤ 10 000 units, ≤ 5 000 paints — see `Limits`), so main-thread work is fine.
- CSV/JSON parsing of large files happens off the main actor (a `nonisolated`/`async`
  function returning plain DTOs), then results are applied to the context on the main
  actor. See `08`.
- File reads/writes use `async` `FileImporter`/`FileExporter` callbacks.

## 8. Error & empty-state philosophy

- Every list has an **empty state** with primary actions (import / template / add / demo),
  mirroring the web empty states in `render/armies.js` and `render/paints.js`.
- Every list has a **filtered-empty state** ("No matching …") with a Clear filters button.
- User-facing errors (import failures, oversized files, restore problems) surface as a
  results sheet (imports) or a toast (everything else), matching the web copy where shown.
