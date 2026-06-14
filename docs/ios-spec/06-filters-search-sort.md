# 06 — Filters, Search, Sort, Quick Views & Tags

Mirrors: the filter machinery in `js/render/armies.js` (`visibleArmies`, `unitPassesFilters`,
`unitMatchesSearch`, `sortArmies`, `sortUnitEntries`, `renderArmyFilters`, the filter-pref
persistence) and `js/core/tags.js`, `js/core/members.js` (`unitMatchesStateFilter`,
`unitPassesQuickView`).

This is the Armies-tab filtering pipeline. (Paint filters are simpler — see `05`.)

## 1. Filter state

All persisted on `AppConfiguration` (`01`). Plus ephemeral `searchTerm` in view `@State`.

| Pref | Values | Default |
|------|--------|---------|
| `gameFilter` | "All" or a game token | All |
| `factionFilter` | "All" or a faction name | All |
| `stateFilter` | "All" or a pipeline key | All |
| `sourceFilter` | "All" or a source string | All |
| `tagFilter` | "All" or a tag (without `#`) | All |
| `spearheadOnly` | bool | false |
| `quickViewRaw` | all / backlog / wip / ready | all |
| `armySortRaw` | import / name / progress | import |
| `unitSortRaw` | name / state | name |
| `searchTerm` | free text (ephemeral) | "" |

`filtersActive` = `gameFilter≠All ∨ factionFilter≠All ∨ !searchTerm.isEmpty ∨
stateFilter≠All ∨ sourceFilter≠All ∨ spearheadOnly ∨ quickView≠all ∨ tagFilter≠All`
(mirrors `filtersActive()`). Drives the `(filtered)` stat scoping and the filtered-empty
state.

## 2. The visible-armies builder

This is the single source of truth for what the Armies list shows. Port `visibleArmies`
(render/armies.js 202–221) as a pure function over fetched armies + the config + per-army
pipeline. Steps, in order:

1. **Army-level filter:** keep armies where `gameFilter` matches `army.game` (or All) **and**
   `factionFilter` matches `army.faction` (or All).
2. **Per-army, build unit entries** `(unit, originalOrder)`:
   - If `searchTerm` non-empty: keep units passing `unitMatchesSearch` (§4).
   - Keep units passing `unitPassesFilters` (§3).
   - Sort entries by `unitSort` (§5).
3. **Drop empty armies** only when filters are active: if `filtersActive`, keep an army only
   if it has ≥ 1 matching unit; otherwise keep all armies (even empty ones show, so users can
   add units). (Mirrors the final `.filter` line 220.)
4. **Sort armies** by `armySort` (§5).

Return `[(army, visibleUnits)]`. The stats header, meter, and list all consume this.

> Important nuance: the unit's **original `order`** must travel with each entry so row
> actions target the correct `Unit` (the web carries `unitEntries` with original indices to
> avoid acting on the wrong row after sorting). On iOS you act on the `Unit` object/`id`
> directly, which sidesteps the index-bug class entirely — prefer passing the `Unit`.

## 3. Unit filter predicate

Mirror `unitPassesFilters` (170–177):

```swift
func unitPassesFilters(_ u: Unit, pipeline: [PipelineStage], cfg: AppConfiguration) -> Bool {
    if !unitMatchesStateFilter(u, cfg.stateFilter) { return false }     // 04 §8
    if cfg.sourceFilter != "All", u.source != cfg.sourceFilter { return false }
    if cfg.spearheadOnly, u.spearhead != true { return false }
    if cfg.tagFilter != "All", !Tags.extract(u.notes).contains(cfg.tagFilter) { return false }
    if !unitPassesQuickView(u, pipeline: pipeline, quickView: cfg.quickView) { return false } // §6
    return true
}
```

- **State filter** is squad-aware: a tracked unit matches if **any** member's effective
  state equals the filter (`04 §8`).
- **Spearhead only** keeps `spearhead == true` (nil/false excluded).

## 4. Search

Mirror `unitMatchesSearch` (161–168). Case-insensitive `contains` over the haystack:
`unit.name + " " + source + " " + state + " " + notes + " " + memberStatesAndNotes + " " +
armyName`. For tracked units, `memberStatesAndNotes` joins each member's `state` + `notes`.
Debounce 200 ms before recomputing.

## 5. Sorting

Mirror `sortArmies` (192–200) and `sortUnitEntries` (179–190):

- **Armies:**
  - `import` → by `Army.sortIndex` ascending (web "csv" = first-seen import order).
  - `name` → `name` localized ascending.
  - `progress` → by `Pipeline.progress(army.units)` ascending ("Least complete" first).
- **Units within an army:**
  - `name` → `unit.name` localized ascending.
  - `state` → by pipeline index of `unit.state` (global pipeline order), tie-break by name.

Use `localizedStandardCompare` for name sorts.

## 6. Quick views

Mirror `unitPassesQuickView` (members.js 116–127). Tests the unit's set of states (effective
states for tracked units, else `[unit.state]`):

| View | Keep unit if … |
|------|----------------|
| `all` | always |
| `backlog` | any state == first pipeline stage |
| `wip` | any state ∉ doneStates **and** ≠ first stage |
| `ready` | any state ∈ doneStates (`Based`, `Done`) |

Presented as a segmented "View" control: All / Backlog / WIP / Table-ready.

## 7. Tags

Mirror `js/core/tags.js`:

```swift
enum Tags {
    /// All #word tags in notes, lowercased, without the leading #. Regex: #[\w-]+
    static func extract(_ notes: String) -> [String]
}
```

- The Tag filter chips list `All` + the sorted union of all tags across all unit notes
  (mirrors `allNoteTags`). Hidden when there are no tags.
- A tag chip is displayed as `#tag`; selecting filters to units whose notes contain that tag.

## 8. Filters bar UI

Mirror `renderArmyFilters` (294–433). Lay out as chip rows / pickers:

- **Game** — chips (or a `Menu`/segmented when many). `All` + distinct games in collection.
- **Faction** — chips with a colour **dot** (the faction accent from `07`) before each label;
  `All` + distinct factions. **Compaction rule:** when there are **> 8** factions, render
  Game and Faction as **dropdown pickers** instead of chips (mirrors `compact = facs.length > 8`).
- **View** — the quick-view segmented control (§6).
- **Tag** — chips (only if tags exist).
- **State** — picker `All` + pipeline keys.
- **Source** — picker `All` + distinct unit sources (sorted).
- **Spearhead only** — toggle.
- **Sort armies** — picker (Import order / Name / Least complete).
- **Sort units** — picker (Name / State).

On compact width consider collapsing the lower controls into a "Filters" sheet/`Menu` with
a badge when any are active. Preserve scroll position on update (web preserves
`host.scrollTop`); on iOS this is automatic if you don't rebuild identity.

## 9. Clearing filters

`clearArmyFilters` (113–125): reset all of the above to defaults, clear search, persist.
Exposed via the filtered-empty state button and (optionally) a toolbar "Clear filters" when
`filtersActive`.

## 10. Persistence & restore

On launch, load persisted prefs from `AppConfiguration` into the filter state (mirrors
`ensureFilterPrefs`). On every change, write back (mirrors `persistFilterPrefs`, silent —
no toast). With SwiftData this is just mutating the config row; it autosaves.

## 11. Tests (see 11)
- `visibleArmies` with combinations of game+faction+state+quickView+tag+search.
- State filter squad-awareness.
- Quick-view classification for backlog/wip/ready incl. tracked units.
- Sort stability and ordering for all three army sorts and both unit sorts.
- Tag extraction (`#repaint`, `#kitbash-2`, ignoring `#` in URLs is not required — match the
  regex exactly).
