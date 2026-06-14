# 07 — Factions & Presets

Mirrors: `js/data/factions/` (`defs-40k.js`, `defs-aos.js`, `defs-other.js`, `aliases.js`,
`build.js`, `games.js`, `contrast.js`) and `js/ui/settings-panel.js` (`openFactionSettings`,
`openArmyPipelineSettings`). Also `docs/FACTION_PRESETS.md`.

Each army resolves a **crest** (≤ 8-char abbreviation) and an **accent colour** from its
`game` + `faction`, via a built-in catalogue, overridable per-faction (user settings) or
per-army (theme overrides).

## 1. The catalogue (port verbatim)

Port the faction definitions exactly from the three JS files into
`Domain/Factions/FactionDefs.swift`. **Do not paraphrase the data** — copy every
`{ label, crest, color, games, aliases? }` entry. The canonical source files are:

- `js/data/factions/defs-40k.js` — 40k factions (~30 entries).
- `js/data/factions/defs-aos.js` — Age of Sigmar (24 entries).
- `js/data/factions/defs-other.js` — TOW, 30k, Necromunda, Warcry, Blood Bowl, MESBG, and a
  cross-game `Terrain` entry (games `.all`).
- `js/data/factions/aliases.js` — legacy CSV label → canonical label map.

```swift
struct FactionDef: Hashable {
    let label: String
    let crest: String
    let color: String       // hex
    let games: [String]     // e.g. ["40k"], or SupportedGames.all for Terrain
    let aliases: [String]   // default []
}

enum SupportedGames {
    static let all = ["40k", "AoS", "TOW", "30k", "Necromunda", "Warcry", "Blood Bowl", "MESBG"]
}

enum FactionDefs {
    static let all: [FactionDef] = FORTY_K + AOS + OTHER   // port each array
    static let aliases: [String: String] = [ /* port FACTION_ALIASES */ ]
}
```

> The `G` shorthand (`games.js`) just maps to single-element arrays except `G.all =
> SupportedGames.all`. Inline the arrays directly in Swift; no need to port `G`.

## 2. Derived maps

Port `buildPresetMaps` (build.js 13–36) to produce, at load time:

- **`composite: [String: (crest, color)]`** keyed `"Game:Faction"` (the primary lookup).
- **`flat: [String: (crest, color)]`** keyed by label and each alias (fallback when no game).
- **`canonical: [String: [String]]`** — game → list of faction labels (drives the New Army
  faction picker, grouped by game; mirrors `CANONICAL_FACTIONS`).
- A lowercase-label→canonical map for `normalizeFactionLabel` (build.js 44–63), combining
  def labels, def aliases, and `FACTION_ALIASES`.

```swift
let key = compositePresetKey(game, faction)   // "Game:Faction" if both, else faction
```

`compositePresetKey(game, faction)` (build.js 7–11): trim both; if both non-empty →
`"\(game):\(faction)"`, else the faction alone.

## 3. Resolution

Port `normalizeFactionLabel`, `resolveFactionPreset`, `getArmyPresentation`,
`syncArmyThemeFromPresets` (build.js). The fallback colour is `#888`
(`FACTION_PRESET_FALLBACK_COLOR`).

```swift
enum FactionResolver {
    /// Canonicalize a possibly-aliased faction label (case-insensitive). build.js normalizeFactionLabel
    static func normalize(_ faction: String) -> String

    /// Resolve (crest, color). Order: user override (composite) → catalogue composite (if game)
    ///  → catalogue flat (if no game) → fallback (first 2 chars uppercased, "#888").
    static func resolve(faction: String, game: String,
                        overrides: [FactionPresetOverride]) -> (crest: String, color: String)

    static func isFallback(_ color: String) -> Bool { color == "#888" }
}
```

`resolveFactionPreset` semantics (build.js 81–96):
1. Merge maps: defaults flat + defaults composite + user overrides (overrides win).
2. `label = normalize(faction)`.
3. If `game` non-empty: try `composite["Game:label"]`. Else try `flat[label]`.
4. Miss → `(label.prefix(2).uppercased() or "??", "#888")`.

> User overrides are stored as `[FactionPresetOverride]` keyed by composite `"Game:Faction"`
> (`01`). When merging, convert that array to a `[key: (crest, hex)]` dict.

### Army presentation
Port `getArmyPresentation` (build.js 108–114): an army's displayed crest/colour =
`crestOverride ?? resolved.crest`, `colorOverride ?? resolved.color`. On iOS the `Army`
stores only the overrides (`01`); resolve the rest live every render. Provide:

```swift
extension Army {
    func presentation(overrides: [FactionPresetOverride]) -> (crest: String, color: String) {
        let r = FactionResolver.resolve(faction: faction, game: game, overrides: overrides)
        return (crestOverride ?? r.crest, Color-safe(colorOverrideHex ?? r.color))
    }
}
```

## 4. Where presets are used

| Use | Detail |
|-----|--------|
| Army card crest + accent | `03 §6.1` |
| Faction filter chip dots | `06 §8` — the accent dot before each faction label |
| New-army faction picker | grouped by game via `canonical` map (`03 §6.5`) |
| CSV import warnings | unknown faction → fallback grey + warning (`08`) |
| CSV export | resolved crest/colour written to optional `Crest`/`Color` columns (`08`) |
| Reset army theme (◐) | `syncArmyThemeFromPresets` → clear overrides; on iOS just set `crestOverride = nil; colorOverrideHex = nil` (`03 §6.1`) |

## 5. Faction overrides editor (settings)

Mirror `openFactionSettings` (settings-panel.js 52–81). The web uses a free-text
`Game:Faction,Crest,#hex` per-line editor seeded with the factions present in the user's
collection. On iOS, build a proper form instead of raw text:

- **`FactionOverridesSheet`** lists every distinct `(game, faction)` pair in the collection
  (at least one row; if empty, seed `40k:Custom`). For each:
  - Show the composite key `"Game:Faction"`.
  - Editable **Crest** field (≤ 8 chars).
  - Editable **Colour** — a colour well/picker producing a hex; default to the currently
    resolved value.
- On save: build `[FactionPresetOverride]` from edited rows (crest clamped to 8 chars, hex
  via `safeColor`), and store on `AppConfiguration.factionOverrides`. An empty result clears
  overrides (store `[]`).
- After applying, every army re-resolves live (no per-army mutation needed since we resolve
  on the fly — unlike the web's `applyFactionPresets` which also rewrites stored
  crest/colour). This is simpler and correct because iOS stores only overrides.

## 6. Per-army pipeline editor

Mirror `openArmyPipelineSettings` (settings-panel.js 31–50) — placed here because it's the
army ⚙ action and shares the editor pattern.

- **`ArmyPipelineEditorSheet`**: a **Mode** picker — "Use global pipeline" vs "Custom for
  this army" — plus a stage editor (list of `(name, colour)` rows; add/remove/reorder).
- Seed from `Pipeline.forArmy(army, global:)`.
- Save: if "global" → set `army.customPipeline = nil`. If "custom" → parse rows to
  `[PipelineStage]` (drop blank names; `safeColor` each hex); if empty, ignore. Set
  `army.customPipeline`.
- The global pipeline editor (`PipelineEditorSheet`, `09`) is the same UI without the Mode
  picker, writing to `AppConfiguration.globalPipeline`.

> The web uses a raw textarea (`Name,#hex` per line). Prefer a structured editor on iOS:
> a `List` of rows with a `TextField` for name and a `ColorPicker` for colour, an Add
> button, and swipe-to-delete + drag-to-reorder. Parsing/validation rules are identical
> (`safeColor`, drop blank-name rows, max 30 stages).

## 7. Contrast audit (developer tool — optional)

`contrast.js` computes WCAG-ish contrast of each faction colour against the dark/light
surfaces and flags low-contrast accents. This is a **dev/test utility**, not user-facing.
Port `parseHexColor`, `relativeLuminance`, `contrastRatio`, and `auditFactionContrasts` into
the **test target** (or a debug-only helper) and add a test asserting the catalogue's
contrast issues don't regress (mirrors any existing contrast test). `THEME_SURFACES` =
dark `#15171e`, light `#fffdf8` (must match the design tokens in `10`).

## 8. Tests (see 11)
- `compositePresetKey` with/without game.
- `normalize` for aliases (e.g. "Sisters of Battle" → "Adepta Sororitas",
  "Heretic Astartes: Death Guard" → "Death Guard", "Eldar" → "Aeldari").
- `resolve` composite hit, flat hit, fallback (unknown faction → 2-char uppercase + #888).
- Override precedence over catalogue.
- `getArmyPresentation` honouring crest/colour overrides.
- Catalogue integrity: every def has non-empty label/crest, valid hex colour, non-empty
  games; crest ≤ 8 chars.
