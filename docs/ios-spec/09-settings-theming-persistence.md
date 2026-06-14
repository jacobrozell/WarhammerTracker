# 09 — Settings, Theming, Persistence & Undo

Mirrors: `js/ui/theme.js`, `js/core/store.js` (persistence, undo stack, settings),
`js/ui/backup-reminder.js`, `js/ui/toast.js`, `js/core/constants.js` (`DEFAULT_SETTINGS`).

## 1. Settings model

`AppConfiguration` (defined in `01`) is the single settings row. It replaces the web
`settings` object. Access via a small helper:

```swift
enum Config {
    /// Fetch the single AppConfiguration row, creating it if absent.
    @MainActor static func current(_ ctx: ModelContext) -> AppConfiguration
}
```

Call this once at app start to guarantee the singleton exists, and read it where needed.
Defaults mirror `DEFAULT_SETTINGS` **except theme**: the web default is `dark`; on iOS the
default is **`system`** (respect the platform convention). All other fields default to their
"All"/false/empty values (`01 §2.5`).

## 2. Theming

Mirror `theme.js`. Three preferences, cycling **dark → light → system**:

```swift
enum ThemePreference: String { case dark, light, system }

extension ThemePreference {
    /// SwiftUI color scheme override. system → nil (follow device).
    var colorScheme: ColorScheme? {
        switch self { case .dark: .dark; case .light: .light; case .system: nil }
    }
    var next: ThemePreference { switch self { case .dark: .light; case .light: .system; case .system: .dark } }
    var label: String { rawValue.capitalized }
}
```

- Apply at the scene root: `RootView().preferredColorScheme(pref.colorScheme)`.
- `system` lets the OS drive light/dark; SwiftUI updates automatically on device change (no
  manual `matchMedia` listener needed — the web needs one, we don't).
- **Settings UI**: a `ThemePicker` (segmented control Dark/Light/System) in the Settings
  section, writing `AppConfiguration.themeRaw`. (The web uses a single cycling button; a
  3-way picker is the idiomatic iOS equivalent. A toolbar cycle button is acceptable too.)
- The design tokens for each scheme live in `10`; the resolved scheme drives them.

## 3. Persistence

SwiftData replaces `localStorage` and the entire `store.js` persist/notify machinery:

- **Autosave** is on (default `ModelContainer` behaviour). Mutations to `@Model` objects and
  the config row persist automatically; no explicit `save()` needed except after large batch
  imports where you may call `try ctx.save()` to flush deterministically before showing a
  results sheet.
- The web's `persist()`/`notify()`/`subscribe()`/`beginBatch`/`endBatch` have **no iOS
  port** — they exist to bridge a non-reactive DOM. Observation handles refresh.
- The "Saved locally" toast is **dropped** for routine edits (would be noisy and redundant).
  Keep toasts only for discrete actions: import, export/backup, restore, clear-all,
  bulk-advance, undo, delete (with undo hint), and error conditions.

## 4. Undo

The web keeps a hand-rolled undo stack (`store.js` 32–49, 261–294) of 30 entries covering:
**unit delete, army delete, unit state change, batch state change (bulk advance)**. Name/
qty/source/notes edits are **not** undoable. Squad member edits are not individually
undoable.

On iOS, implement `Support/UndoManagerService.swift` mirroring this scope. Two viable
approaches — **choose the explicit stack** for fidelity:

### Recommended: explicit typed stack
```swift
@Observable @MainActor
final class UndoManagerService {
    enum Action {
        case deleteUnit(armyID: UUID, unitSnapshot: UnitSnapshot, order: Int)
        case deleteArmy(snapshot: ArmySnapshot)
        case unitState(unitID: UUID, previousState: String)
        case batchStates([(unitID: UUID, previousState: String)])
    }
    private(set) var stack: [Action] = []   // cap 30, drop oldest
    var canUndo: Bool { !stack.isEmpty }

    func record(_ action: Action)
    func undo(_ ctx: ModelContext)          // pop + reverse, mirroring undoLast()
}
```

- **Snapshots** are plain value copies (incl. members) so a deleted unit/army can be
  re-inserted with its data and `order`/`sortIndex` (mirrors `structuredClone` + splice
  restore in `undoLast`).
- `unitState` / `batchStates` restore prior `state` values silently (no new undo entry —
  matches the `skipUndo` path).
- Recording rules (mirror the web):
  - Deleting a unit/army records before removal.
  - Changing a unit's state via picker or `→` records the previous state (only if it actually
    changes; the web checks `patch.state !== unit.state`).
  - Bulk advance (army or visible) records **one** `batchStates` entry for the units that
    will change (`pushUndoBatchStates`).
- Cap at 30; drop oldest on overflow.

### System integration
- Wire to the **shake-to-undo** / three-finger-swipe gesture and the Edit menu by exposing
  an `UndoManager`-backed action, or simply provide the **↩ Undo toolbar button** (disabled
  when `!canUndo`) as the primary affordance (matches the web button). A keyboard `⌘Z` on
  iPad hardware keyboards should also trigger it.
- After delete actions, toast "Removed — undo available" / "Army deleted — undo available".
  After undo, toast "Undone".

> Do **not** rely solely on SwiftData's built-in `ModelContext.undoManager` — it would undo
> *all* changes including the non-undoable edits (name/qty/notes), diverging from web scope.
> The explicit stack keeps parity. (You may still set `undoManager` for system-gesture
> plumbing, but gate it to the same action set, or drive it from the explicit stack.)

## 5. Backup reminder

Mirror `backup-reminder.js`. On launch, if there is any data and the last Full backup was
≥ 14 days ago (or never), show a one-time-per-session toast: "Tip: export a Full backup —
CSV exports do not include pipeline or theme" (7s).

- "per session" → gate with a process-lifetime flag (e.g. a `@State`/service bool set once),
  analogous to the web `sessionStorage` key. Don't persist the "reminded" flag across
  launches.
- `lastBackupAt` is set on JSON export (`08 §7`).

## 6. Toasts

Mirror `toast.js`: a transient bottom banner with a message and duration. Implement a
`ToastCenter` (`@Observable`) injected at root; an overlay view renders the current toast
with a fade and `accessibilityLiveRegion`/`.accessibilityAddTraits(.updatesFrequently)` so
VoiceOver announces it (web uses `role=status aria-live=polite`). Default ~1.2–2s; some
calls specify longer (2.5–7s) — carry the durations from the call sites.

## 7. Clear all data

Mirror `clearAllData` (store.js 193–198) + the masthead button. Confirm "Delete all armies,
paints, and settings in this browser?" → "…on this device?". On confirm: delete all
`Army`/`Paint`, reset the `AppConfiguration` row to defaults, clear the undo stack. Toast
"All data cleared".

## 8. Settings screen layout

A `Form`/`List` (presented as a sheet from a gear toolbar item, or a third tab — prefer a
**toolbar gear → sheet** to keep two primary tabs):

- **Appearance**: Theme picker (§2).
- **Painting pipeline**: edit global pipeline → `PipelineEditorSheet` (`07 §6`).
- **Factions**: crest/colour overrides → `FactionOverridesSheet` (`07 §5`).
- **Data**: Full backup, Restore backup, Sample data, Export/Import CSV shortcuts, Clear all
  data (danger). (`08`)
- **About**: app name "The Muster Roll", version, the flavour footer text ("For the
  Emperor · …").

## 9. Tests (see 11)
- Theme cycle order and `colorScheme` mapping.
- Undo: delete unit → undo restores at correct order with members; delete army → undo
  restores; state change → undo reverts; bulk advance → single undo reverts all; 30-cap drop;
  non-undoable edits leave the stack unchanged.
- Backup reminder threshold (13 vs 14+ days; never-backed-up; empty collection → no nudge).
- Clear-all resets config to defaults and empties stores.
