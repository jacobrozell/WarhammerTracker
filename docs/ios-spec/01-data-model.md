# 01 — Data Model (SwiftData)

Mirrors: `js/core/constants.js` (typedefs), `js/core/store.js`, `js/core/members.js`,
`js/data/sanitize.js` (caps), `js/core/limits.js`.

This is the foundation for every other spec. The web app stores a single JSON blob:
`{ version, collection: Army[], paints: Paint[], settings }`. We decompose that into
SwiftData models.

---

## 1. Entity overview

```
AppConfiguration (singleton)
Army 1 ──< Unit 1 ──< SquadMember
Paint  (standalone)
```

- `Army` has many `Unit` (cascade delete, ordered by `order`).
- `Unit` has zero-or-many `SquadMember` (cascade delete, ordered by `index`).
- `Paint` is standalone.
- `AppConfiguration` is a single-row settings entity.

Value types stored inline (Codable, not SwiftData models):
- `PipelineStage { key: String, hex: String }`
- `FactionPresetOverride { key: String, crest: String, hex: String }`

---

## 2. Models

### 2.1 `Army`

Mirrors the web `Army` typedef: `{ army, game, faction, crest, color, crestOverride?,
colorOverride?, pipeline?, units }`. Note the web stores resolved `crest`/`color` AND
overrides; on iOS we store **only overrides** and resolve crest/colour live from the
catalogue (see `07`), because live resolution is what the web app trends toward
(`getArmyPresentation`). Keep `crest`/`color` out of the model.

```swift
@Model
final class Army {
    // Identity. Web keys armies by their display name; we add a stable UUID so renames
    // don't fracture the collection (addresses web backlog item "Army stable IDs").
    var id: UUID = UUID()

    var name: String = ""          // web: `army` (display label, also the grouping key on import)
    var game: String = ""          // e.g. "40k", "AoS"  (see SupportedGames)
    var faction: String = ""       // e.g. "Grey Knights"

    var crestOverride: String?     // ≤ 8 chars; nil = use faction preset
    var colorOverrideHex: String?  // validated hex; nil = use faction preset

    // nil = use the global pipeline. Non-empty = army-specific stages.
    var customPipeline: [PipelineStage]?

    // UI/persisted view state (web kept these in settings.collapsedArmies + import order)
    var sortIndex: Int = 0         // first-seen / import order; drives "Import order" sort
    var isCollapsed: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \Unit.army)
    var units: [Unit] = []

    init(name: String, game: String, faction: String) {
        self.name = name; self.game = game; self.faction = faction
    }
}
```

**Uniqueness:** the web treats `army` (name) as unique within the collection. Enforce
this in app logic on create/rename (reject duplicates, as `addArmy`/`renameArmy` do — they
return `false`). Do **not** use a SwiftData `@Attribute(.unique)` on `name` (it would
fight renames and blocks CloudKit later). See §6.

### 2.2 `Unit`

Mirrors web unit row: `{ unit, qty, source, state, spearhead?, notes, members? }`.

```swift
@Model
final class Unit {
    var id: UUID = UUID()

    var name: String = ""          // web: `unit`
    var qty: Int = 1               // ≥ 1, clamped 1...9999
    var source: String = ""
    var state: String = ""         // a pipeline stage key; default = first stage
    var notes: String = ""

    // Tri-state, matching web semantics:
    //   nil   = army/game does not use spearhead (column omitted) → no control shown
    //   false = applicable but not a spearhead pick
    //   true  = spearhead pick
    var spearhead: Bool?

    var order: Int = 0             // position within the army

    var army: Army?

    @Relationship(deleteRule: .cascade, inverse: \SquadMember.unit)
    var members: [SquadMember] = []

    init(name: String, qty: Int = 1, source: String = "", state: String, notes: String = "") {
        self.name = name; self.qty = qty; self.source = source
        self.state = state; self.notes = notes
    }
}
```

### 2.3 `SquadMember`

Mirrors web `{ state?, notes? }` member, but we add an explicit `index` because
SwiftData relationships are unordered. The web infers index from array position.

```swift
@Model
final class SquadMember {
    var id: UUID = UUID()
    var index: Int = 0             // 0-based model position within the unit
    var state: String?             // nil = inherit the unit's state
    var notes: String?             // nil = inherit the unit's notes (for display)
    var unit: Unit?

    init(index: Int, state: String? = nil, notes: String? = nil) {
        self.index = index; self.state = state; self.notes = notes
    }
}
```

`members` is either empty (single-unit tracking) or sized exactly to the unit's model
count (per-model tracking enabled). See `04-squad-tracking.md`.

### 2.4 `Paint`

Mirrors web `Paint`: `{ name, type, swatch, qty, brand, source, notes, low? }`.

```swift
@Model
final class Paint {
    var id: UUID = UUID()
    var name: String = ""
    var type: String = ""          // "" or one of the known types (see 05)
    var swatchHex: String = "#777" // derived from type on create/import; persisted
    var qty: Int = 1               // ≥ 1, clamped 1...9999
    var brand: String = ""
    var source: String = ""
    var notes: String = ""
    var low: Bool = false          // "running low / need more"

    init(name: String, type: String = "", swatchHex: String = "#777",
         qty: Int = 1, brand: String = "", source: String = "", notes: String = "", low: Bool = false) { … }
}
```

**Uniqueness:** the web treats paint `name` as unique case-insensitively
(`addPaint`/`updatePaint` reject dup names; import merges duplicates). Enforce in app
logic, not via `@Attribute(.unique)`.

### 2.5 `AppConfiguration` (settings singleton)

Mirrors web `settings`. One row only.

```swift
@Model
final class AppConfiguration {
    var id: UUID = UUID()

    // Theme: stored as raw string "dark" | "light" | "system"
    var themeRaw: String = "system"

    // Global pipeline override. nil = use DEFAULT_PIPELINE (see 02).
    var globalPipeline: [PipelineStage]?

    // User faction crest/colour overrides, keyed "Game:Faction" (see 07).
    var factionOverrides: [FactionPresetOverride] = []

    // Persisted filter/sort prefs (see 06). Stored as raw strings/bools.
    var gameFilter: String = "All"
    var factionFilter: String = "All"
    var stateFilter: String = "All"
    var sourceFilter: String = "All"
    var tagFilter: String = "All"
    var spearheadOnly: Bool = false
    var quickViewRaw: String = "all"     // all | backlog | wip | ready
    var armySortRaw: String = "import"   // import | name | progress   (web "csv" → "import")
    var unitSortRaw: String = "name"     // name | state

    // Paint tab filter prefs (web kept these in-memory only; we persist for nicety)
    var paintTypeFilter: String = "All"
    var paintBrandFilter: String = "All"
    var paintLowOnly: Bool = false

    var lastBackupAt: Date?              // for the 14-day backup reminder (09)

    init() {}
}
```

> Implementation note: `armySortRaw` uses `"import"` where the web used `"csv"`. When
> importing/exporting JSON backups, map `csv ↔ import` for compatibility (see `08`).

---

## 3. Value types

```swift
struct PipelineStage: Codable, Hashable, Identifiable {
    var key: String     // display name, e.g. "Primed"
    var hex: String     // validated colour, e.g. "#f97316"
    var id: String { key }
}

struct FactionPresetOverride: Codable, Hashable, Identifiable {
    var key: String     // "Game:Faction" composite, e.g. "40k:Grey Knights"
    var crest: String   // ≤ 8 chars
    var hex: String     // validated colour
    var id: String { key }
}
```

Both are `Codable` so SwiftData persists them inline as JSON. Keep them `Hashable` for
SwiftUI `ForEach`.

---

## 4. Derived properties & domain functions

These are **not stored**; they live as pure functions in `Domain/` (so they're unit-testable
without SwiftData) and/or computed properties that call them. Full behaviour in `02`/`04`.

- `modelCount(name:qty:) -> Int` — parentheses maths (`02 §ModelCount`).
- `Unit.modelCount` — computed: `ModelCount.of(name: name, qty: qty)`.
- `Unit.hasSquadMembers` — `!members.isEmpty`.
- `Unit.squadSize` — `modelCount`.
- `SquadMember effective state/notes` — inherit from unit when nil (`04`).
- `Army.modelCount` / progress / segments — over `units` (`02`).

> **Do not** make these `@Transient` stored — express them as plain computed `var`s or
> free functions. `@Transient` is only needed if you want a non-persisted *stored* property.

---

## 5. Limits

Port `js/core/limits.js` into `Domain/Limits.swift`. These gate imports and backups (`08`)
and inform UI copy.

```swift
enum Limits {
    static let maxImportBytes   = 8 * 1024 * 1024   // 8 MB
    static let maxArmies        = 500
    static let maxPaints        = 5_000
    static let maxUnitsPerArmy  = 500
    static let maxUnitsTotal    = 10_000
    static let maxStringLen     = 500
    static let maxNotesLen      = 2_000
    static let maxSquadMembers  = 99                 // web caps members at 99 on restore
    static let maxPipelineStages = 30
}
```

There is no `localStorage` quota on iOS, so the web's `STORAGE_BUDGET_BYTES` /
`storage-warn` toast is dropped. Keep the row/string caps — they protect against malicious
or corrupt import files (mirrors `sanitize.js`).

All user-entered strings are clamped to these lengths on save (trim + `.prefix(maxLen)`),
matching `capStr` in `sanitize.js`.

---

## 6. Uniqueness, ordering & integrity rules

| Rule | Web behaviour | iOS behaviour |
|------|---------------|---------------|
| Army name unique | `addArmy`/`renameArmy` reject dups | Check existing names (case-sensitive, matching web) before insert/rename; surface a toast on conflict |
| Paint name unique (case-insensitive) | `addPaint`/`updatePaint` reject; import merges | Same: reject in add/edit, merge on import |
| Unit order | array order; import = first-seen | maintain `Unit.order`; renumber on add/move/duplicate/delete |
| Army order | array order; sort pref `csv` = import order | maintain `Army.sortIndex`; assign next index on create/import |
| Squad members sized to model count | `resizeSquadMembers` on qty/name change | on any edit that changes `modelCount`, resize members (add `{}` / truncate) — `04` |
| Cascade delete | manual splice | `.cascade` delete rules handle units→members, army→units |

**Renumbering helper:** after structural changes, normalize `order` to `0..<count` within
the affected army (and `sortIndex` across armies) to keep them contiguous.

---

## 7. Color validation (`safeColor`)

Port `safeColor` from `js/core/dom.js` exactly into `Domain` (used by import, pipeline
editor, faction overrides):

```swift
func safeColor(_ raw: String?) -> String {
    let s = (raw ?? "").trimmingCharacters(in: .whitespaces)
    // Accept #RGB, #RGBA, #RRGGBB, #RRGGBBAA (3–8 hex digits after #)
    if s.range(of: "^#[0-9a-fA-F]{3,8}$", options: .regularExpression) != nil { return s }
    return "#888"
}
```

A `Color(hex:)` initializer should parse these forms for rendering (see `10`).

---

## 8. Migration & versioning

The web uses `APP_VERSION = 3` with a `runMigrations()` hook and legacy-key migration.
On iOS:

- Use a **`VersionedSchema`** + **`SchemaMigrationPlan`** from day one, even with one
  version (`SchemaV1`). This gives a clean place to add lightweight/custom migrations
  later — mirroring the intent of `runMigrations()`.
- The **JSON backup format** carries its own `version` field (start at `3` to stay
  byte-compatible with web backups — see `08`). Backup import maps version-3 web JSON onto
  the SwiftData models. This decouples on-disk schema version from the interchange format.

```swift
enum SchemaV1: VersionedSchema {
    static var versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [Army.self, Unit.self, SquadMember.self, Paint.self, AppConfiguration.self]
    }
}
enum MusterMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
```

---

## 9. CloudKit readiness (NOT enabled in v1)

To keep the door open for a later `.modelContainer(..., cloudKitDatabase: .automatic)`
without a model rewrite, follow CloudKit's SwiftData constraints **now**:

- **No `@Attribute(.unique)`** anywhere (CloudKit forbids it). Uniqueness is enforced in
  app logic (§6). ✅ already specced.
- **All properties have defaults or are optional** (CloudKit requires it). ✅ every
  property above has a default or is `Optional`.
- **All relationships optional / have inverses.** ✅ `Unit.army`, `SquadMember.unit` are
  optional; both relationships declare `inverse:`.
- Do not rely on cascade-only invariants that CloudKit can't express; the app logic
  renumbering/resizing covers integrity regardless.

Enabling CloudKit later is then a container-configuration change plus entitlements, not a
data-model migration.

---

## 10. Fixtures

Provide `Army.fixture(...)`, `Unit.fixture(...)`, `Paint.fixture(...)` factory helpers in
the test target and an `AppContainer.previewContainer()` seeded by `DemoLoader` (see `08`)
for previews and tests (`11`).
