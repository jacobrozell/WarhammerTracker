# 03 — Armies Tab

Mirrors: `js/render/armies.js` (the largest web module) and the `#tab-armies` markup in
`index.html`. Read that file alongside this spec; every action below maps to a `data-act`
handler there.

This is the primary screen. Layout, top-down:

```
ArmiesScreen (NavigationStack root)
 ├─ Stats header (7 tiles)                         → §3
 ├─ Collection progress meter + legend             → §4
 ├─ Toolbar: search, Advance visible, Undo, Expand/Collapse, Import/Export menu, +New army  → §5
 ├─ Filters bar (game/faction/view/tag/state/source/spearhead/sort)  → see 06
 └─ List of ArmyCard                               → §6
      └─ each: header (crest, name, meta, %, actions) + meter + unit rows + footer actions
           └─ UnitRow (+ optional SquadMemberRows)  → §7, §8 / 04
```

On iPhone this is a single scrolling screen (a `List` or `ScrollView` + `LazyVStack`).
Stats/meter/toolbar/filters can be a non-sticky header that scrolls away, or pinned — see
`10`. On iPad / regular width, allow a wider content column.

---

## 1. Data flow

- Fetch all `Army` (with units) via `@Query`. Apply filtering/sorting in Swift using the
  pure logic in `06` (`VisibleArmies` builder) — do not attempt full `#Predicate` filtering.
- Per-army pipeline resolved via `Pipeline.forArmy(army, global:)` (`02`).
- All mutations are methods/functions taking the `ModelContext`; SwiftData autosaves and
  Observation refreshes the view. No manual re-render.

## 2. Empty state

When there are **no armies at all** (mirrors `render/armies.js` 845–866):

- Title: **"No armies yet"**
- Body: "Import `warhammer_armies.csv`, download the template, or load the sample
  collection. Then switch to the **Paint Rack** tab for paints."
- Buttons: **⬆ Import Armies CSV** (opens `.fileImporter`), **📄 Download template**
  (exports the army CSV template via `.fileExporter`/ShareLink), **+ New army** (add-army
  sheet, §6.4).
- Accept dropped CSVs here too (`.dropDestination` for `.commaSeparatedText`/`.fileURL`),
  matching the web drop zone.

When armies exist but **filters match nothing** (mirrors 870–882):
- Title **"No matching units"**, body "Nothing matches your current search or filters.",
  button **Clear filters** → resets filter state (`06`).

## 3. Stats tiles

Mirror `renderArmyStats` (244–292). Seven tiles in a horizontal-wrapping grid. When any
filter/search is active, counts are over the **visible/filtered** set and labels gain a
`(filtered)` suffix; otherwise over the whole collection.

| Tile | Value | Notes |
|------|-------|-------|
| Unit Entries | `units.count` | "(filtered)" suffix when scoped |
| Models (est.) | `Σ modelCount` | **accent** tile; tooltip about Qty × (N) |
| Based | count of units with `state == "Based"` | |
| Done | count of units with `state == "Done"` | |
| In Progress | units where state ∉ doneStates **and** ≠ first stage | label has no scope suffix (matches web) |
| On the Sprue | units where `state == firstStage` | |
| Armies | filtered army count, else total | |

"scoped" = any of: game/faction filter ≠ All, non-empty search, state/source filter ≠ All,
spearheadOnly, quickView ≠ all, tag ≠ All (mirrors `filtersActive()`).

Tile tooltips (web `title`) become accessibility hints / a long-press popover on iOS.

> Note the web counts Based/Done by the unit's own `state` only (not per-member). Keep that
> for stat tiles to match exactly.

## 4. Collection progress meter

Mirror the `#overallMeter` block (273–291).

- Label: **"Collection Progress (by model count)"**, or **"Filtered Progress (by model
  count)"** when scoped.
- Percentage: `round(Pipeline.progress(units) * 100)%`.
- Stacked bar: `Pipeline.segments(units)` rendered as proportional coloured rectangles.
- Legend: one `swatch + key` per non-empty segment, in pipeline order.

Reusable as `ProgressMeter(segments:percent:label:)`; the army card reuses a compact
variant (§6, the `.army-bar`).

## 5. Top toolbar

Mirror `.toolbar` (index.html 56–78) + bindings in `app.js`.

- **Search field** — placeholder "Search units, factions, sources…". Debounce 200 ms
  (web parity) before recomputing the visible set; use `.searchable` or a custom field.
  Hardware `/` shortcut is irrelevant on iOS; drop it.
- **→ Advance visible** — advances every visible unit one step (§9). Disabled/no-op toast
  when nothing can advance.
- **↩ Undo** — undo last change; disabled when the undo stack is empty (`09`). Also wired
  to system undo (shake / three-finger swipe).
- **Expand / Collapse** — set all armies `isCollapsed` false/true.
- **Import / export** menu — Import Armies, Append, Army Template, Export Armies (`08`).
- **+ New army** — add-army sheet (§6.4). (Web shows this as `#newArmyBtn` above the list.)

On compact width, collapse secondary actions into a `Menu` (toolbar overflow) and keep
search + Advance prominent. The web makes the → advance button larger on mobile — mirror by
giving it primary styling.

## 6. Army card (`ArmyCard`)

Mirror `armyBlock` (511–550). A card per visible army.

### 6.1 Header (always visible)
- **Crest** badge: resolved `crest` from `getArmyPresentation` (`07`), tinted with the
  army accent colour. Square, rounded, monospaced-ish, ≤ 8 chars.
- **Name** (`army.name`) + meta line: `"<game> · <faction> · <N> entries"`, plus
  `" · custom pipeline"` when `army.customPipeline` is non-empty.
- **Percent complete**: `round(progress*100)%` + "complete".
- **Actions** (icon buttons, in a row; on compact, a `Menu`):
  - ⚙ **Army pipeline** → army pipeline editor sheet (`07`/`09`).
  - ◐ **Reset theme** → clear crest/colour overrides to faction defaults; toast "Faction
    crest & colour reset" (mirrors `army-theme` / `reapplyArmyFactionDefaults`).
  - ✎ **Rename** → text sheet; reject empty/duplicate names.
  - ✕ **Delete** → confirm "Delete entire army "X" and all its units?"; on delete push undo
    + toast "Army deleted — undo available".
- **Chevron / tap target** toggles `isCollapsed`. The whole header (except the action
  cluster) is the toggle, matching the web `data-act="toggle"` with `data-stop` on actions.

The accent colour drives a left border / tint on the card (`--fac` in web).

### 6.2 Army meter
A compact stacked bar (`Pipeline.segments(army.units)`), no legend — the `.army-bar`.

### 6.3 Body (when expanded)
A table-like list:
- Column headers: **Unit · Qty · State · [Spearhead] · Notes · (actions)**. The Spearhead
  header only shows when at least one unit in the army has `spearhead != nil`
  (`army.units.contains { $0.spearhead != nil }`).
- One `UnitRow` per unit (§7), optionally followed by `SquadMemberRow`s (§8 / `04`).
- **Collapsed armies are lazy**: when collapsed, don't build rows. The web shows a
  placeholder "N unit entries — expand to view". On iOS, a `List`/`LazyVStack` already
  defers off-screen rows; simply render nothing in the body when `isCollapsed`. (You can
  show the placeholder text for parity, but it's optional.)

### 6.4 Footer actions (per army, expanded)
Mirror the `.army-foot` row (543–547):
- **+ Add unit** → add-unit sheet: fields Unit name, Qty (number, min 1), Source, State
  (picker over the army's pipeline, default first stage). If any existing unit in the army
  has `spearhead != nil`, new unit gets `spearhead = false`; else `nil`. (Mirrors `add`.)
- **→ Advance all in army** → bulk advance every unit one step, batched, with undo (§9).
- **⧉ Merge duplicates** → merge unit rows with identical `(name, source, state, spearhead,
  members)`, summing qty; toast "Merged N duplicate row(s)" or "No duplicate rows to merge"
  (mirrors `mergeArmyDuplicates`). See §10.

### 6.5 New army flow
Mirror `createArmyFlow` (894–913):
- Sheet fields: **Game** (picker over `SupportedGames`, default "40k"), **Faction**
  (picker grouped by game using `CANONICAL_FACTIONS`, free-text allowed → "Custom" if
  blank), **Army name** (required).
- On submit: reject blank army name; reject duplicate army name (toast). Insert `Army` with
  next `sortIndex`. Crest/colour are resolved live from presets (no stored crest needed).

## 7. Unit row (`UnitRow`)

Mirror `unitRow` (465–509). One row per unit. Editable inline (these are live-editing
controls, not a detail screen):

| Cell | Control | Behaviour |
|------|---------|-----------|
| Unit name | text field | commit on blur/return; trim; clamp length |
| Source | text field (secondary) | commit on blur; trim |
| Qty | number field/stepper, min 1 | clamp ≥ 1; **resize squad members** if tracking on (`04`); update stats live |
| State | menu/picker over pipeline, tinted to stage colour | sets `unit.state`; pushes a state-undo entry (`09`) |
| → next | button (only if a next stage exists) | advance squad default one step (state-undo) |
| Spearhead | star toggle (only when army uses spearhead) | toggles `unit.spearhead` true/false |
| Notes | multiline text field | debounced commit (~300 ms); supports `#tags` |
| Actions | buttons / swipe | see below |

**Row actions** (web shows inline buttons; on iOS prefer **swipe actions** + a context
menu, keeping discoverability):
- ⧉ **Duplicate** → deep-copy the unit (including members) right after it; renumber order
  (`duplicateUnit`).
- ⇄ **Move** → sheet picking a destination army (excludes current); move unit, renumber
  both armies' `order`; toast "Moved to X". No-op toast if no other armies (`moveUnit`).
- ✕ **Delete** → confirm "Remove "X" from <army>?"; delete; push undo; toast "Removed —
  undo available" (`removeUnit`).
- ⊟ **Track as single unit** → only when squad members are on; disables per-model tracking
  (`04`).
- ▸/▾ **Squad toggle** → enable/expand/collapse per-model tracking when modelCount ≥ 2
  (`04`).

If the unit has squad members, the row shows a **squad summary** under the state cell:
`"3× Based, 2× Primed"` (mirrors `squadStateSummary`), and the state picker represents the
squad **default** state.

### Editing & undo nuance
- State changes (`state` cell, `→` button) record an undo entry capturing the prior state
  (`09`). Name/source/qty/notes edits are **not** undoable in the web app — keep that (only
  delete/state/bulk-advance are undoable).
- Notes editing is debounced and must **not** rebuild the row / lose focus mid-typing
  (web uses silent persist + 300 ms timer). On iOS, bind to a `@State` string and commit on
  a debounce or on end-editing.

## 8. Squad member rows

Covered fully in `04-squad-tracking.md`. In the army body, expanded squads render a
`SquadMemberRow` per model beneath the unit row: a `#N` label, a state picker (effective
state, tinted), a `→` advance-member button, and a model-notes field. The Qty/Spearhead
cells show `—`.

## 9. Bulk advance (army & visible)

Two entry points, identical mechanics (mirror `bulk-next` 703–721 and `advanceVisibleUnits`
942–971):

1. Determine the target units (one army's units, or all visible units across armies).
2. Compute which can advance (`Pipeline.canAdvance`); collect prior states for those.
3. Push **one batched undo entry** capturing `[(army, unitID, priorState)]` for the
   changed units (`pushUndoBatchStates`).
4. In a single save batch, call `Pipeline.advanceOneStep` on each advanceable unit.
5. Toast: "Advanced N visible unit(s) — undo available" / nothing-to-advance toast.

"Batched" on iOS = perform all mutations, then a single `context.save()` (or rely on
autosave at end of the run loop). Avoid per-unit toasts/saves.

## 10. Merge duplicates

Mirror `mergeArmyDuplicates` (371–392). Within one army, group units by the composite key
`name \0 source \0 state \0 spearhead \0 membersJSON`. For each group keep the first, sum
`qty` into it, and adopt the first non-empty `notes`. Replace the army's units with the
merged set and renumber `order`. Return the number removed (for the toast). Squad members
participate in the key (units with differing member layouts don't merge).

## 11. Print / share (optional parity)

The web expands all armies before printing. iOS has no print analogue here; a future
"Export collection as PDF/text" is out of scope for v1. The **Export Armies CSV** path
(`08`) is the supported way to get a shareable artefact.

## 12. Accessibility

- Crest badges: `accessibilityLabel("\(faction) crest")`.
- State pickers: label "Painting state"; value announces stage name.
- Spearhead toggle: label "Spearhead", value on/off.
- Stats tiles & meter expose value + label; the meter is decorative-supplemented by the
  legend text. Provide an `accessibilityValue` summarizing "X% complete".
- All icon-only buttons need labels (Duplicate, Move, Delete, Advance, Rename, etc.).
