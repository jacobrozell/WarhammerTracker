# 04 — Per-Model Squad Tracking

Mirrors: `js/core/members.js` (all of it) plus the squad branches in `render/armies.js`
(`memberRow`, `squad-toggle`, `squad-off`, `member-state`, `member-next`, `member-note`)
and store methods `enableSquadMembers`, `disableSquadMembers`, `updateMember`,
`resizeSquadMembers`.

## 1. Concept

A multi-model unit (e.g. `Intercessors (5)`) can be tracked as a single row **or** expanded
so each of its N models has its own pipeline state and notes. This lets a hobbyist mark "3
based, 2 primed" within one squad.

- **Eligible** when `modelCount ≥ 2` (`squadSize`).
- **Off** (default): `unit.members` is empty; the unit has a single `state`.
- **On**: `unit.members.count == modelCount`, each a `SquadMember` with optional overrides.

## 2. Effective state / notes (inheritance)

Mirror `memberEffectiveState` / `memberEffectiveNotes` (members.js 68–81):

```swift
enum Members {
    static func effectiveState(of unit: Unit, at index: Int) -> String {
        if unit.hasSquadMembers, let m = unit.member(at: index), let s = m.state, !s.isEmpty {
            return s
        }
        return unit.state
    }
    static func effectiveNotes(of unit: Unit, at index: Int) -> String {
        if unit.hasSquadMembers, let m = unit.member(at: index), let n = m.notes, !n.isEmpty {
            return n
        }
        return unit.notes
    }
    /// One effective state per model, ordered by member index.
    static func effectiveStates(of unit: Unit) -> [String] {
        let n = unit.hasSquadMembers ? unit.members.count : unit.modelCount
        return (0..<n).map { effectiveState(of: unit, at: $0) }
    }
}
```

`unit.member(at:)` looks up the `SquadMember` whose `index == i` (members are unordered in
SwiftData; never rely on array position).

A member with `state == nil` **inherits** the unit's default state; same for notes.

## 3. Enable / disable

Mirror `ensureSquadMembers` / `clearSquadMembers` / `enableSquadMembers` /
`disableSquadMembers`:

- **Enable** (`squad-toggle` when currently off): only if `modelCount ≥ 2`. Create
  `SquadMember(index: i)` for `i in 0..<modelCount`, all overrides nil (so they inherit).
- **Disable** (`⊟` / `squad-off`): delete all members (cascade), revert to single-unit
  tracking. The unit keeps its own `state`/`notes`.

## 4. Resize on model-count change

Mirror `resizeSquadMembers` (members.js 41–46) and the `updateUnit` hook that calls it
(store.js 209). Whenever an edit changes a tracked unit's `modelCount` — i.e. Qty change or
a name edit that alters the parentheses — **resize members to match**:

- If `members.count < modelCount`: append new `SquadMember(index:)` for the missing tail
  indices (inheriting).
- If `members.count > modelCount`: delete the surplus highest-index members.
- Re-normalize `index` to `0..<modelCount` (contiguous).

This must run on: Qty stepper change, unit-name commit, and CSV import member assignment.

## 5. Expand / collapse (view state only)

The web tracks a separate `collapsedSquads` set (in-memory, per `army:index`) distinct from
whether members exist. On iOS:

- Enabling tracking auto-expands.
- The squad toggle cycles: **off → on+expanded → collapsed → expanded → …** (matches
  `squad-toggle` logic in render/armies.js 652–666). Disabling is a separate `⊟` action.
- Store expand/collapse as **ephemeral view state** (e.g. a `Set<UUID>` of expanded unit IDs
  in the screen's `@State`, or `@State` per row). It is **not** persisted — matching the web
  (`collapsedSquads` resets on reload).

## 6. Member row controls

Mirror `memberRow` (444–463) and §8 of `03`. Each model row:

- **`#N` label** (1-based: `index + 1`).
- **State picker** over the army pipeline, showing the member's **effective** state, tinted
  to that stage's colour.
- **→ advance member** button (only if effective state has a next stage). On tap: compute
  next; if it equals the unit's default state, set member `state = nil` (inherit); else set
  member `state = next`. (Mirrors `member-next`.)
- **Notes field** — placeholder "model note…"; commits to the member's `notes` (nil when
  empty). Debounced like unit notes.
- Qty/Spearhead cells render `—` (not applicable per model).

Editing a member's state picker uses the same inherit-on-match rule: if the chosen value
equals the unit's default `state`, store `nil` (inherit); else store the value (mirrors the
`member-state` change handler 788–795).

## 7. Squad summary

Mirror `squadStateSummary` (members.js 91–102): when tracking is on, show a compact summary
on the unit row built from effective states, e.g. `"3× Based, 2× Primed"`, sorted by count
desc then key asc.

## 8. Interaction with progress & filters

- **Progress / segments** already account for members (`02 §6–7`): a tracked unit
  contributes per-member; an untracked unit contributes `state × modelCount`.
- **State filter** matches a tracked unit if **any** member's effective state equals the
  filter (`unitMatchesStateFilter`, members.js 104–109).
- **Quick views** (backlog/wip/ready) test the set of effective states (`unitPassesQuickView`,
  members.js 116–127). See `06`.
- **Search** includes member states/notes in the haystack (`unitMatchesSearch`,
  render/armies.js 161–168).

## 9. CSV round-trip

Members survive CSV import/export via the `Member`, `MemberState`, `MemberNotes` columns —
see `08 §Armies import` (member assignment, squad grouping by `squadGroupKey`) and
`08 §Armies export` (one CSV row per member when members exist).

## 10. Tests (see 11)

- Enable on a `(5)` unit → 5 members, all inheriting; `effectiveStates` all equal default.
- Override member 0 → only member 0 differs; summary/segments reflect it.
- Qty 1→2 on a `(5)` unit (modelCount 5→10) resizes to 10 members preserving 0–4.
- Advance-one-step semantics including the "clear override when it matches default" rule.
- Disable clears members and keeps the unit's own state.
