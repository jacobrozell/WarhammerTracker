# 02 — Pipeline & Progress

Mirrors: `js/core/pipeline.js`, `js/core/constants.js` (`DEFAULT_PIPELINE`, `DONE_STATES`),
`js/core/members.js` (`modelCount`, effective state).

All logic in this file is **pure** and lives in `Domain/` with no SwiftData/SwiftUI
imports, so it is fully unit-testable (`11`).

---

## 1. The default pipeline

Port `DEFAULT_PIPELINE` verbatim (`constants.js` lines 13–23):

```swift
enum DefaultPipeline {
    static let stages: [PipelineStage] = [
        .init(key: "Unassembled",  hex: "#4a4d57"),
        .init(key: "Assembled",    hex: "#6366f1"),
        .init(key: "Magnetising",  hex: "#0ea5e9"),
        .init(key: "Magnetised",   hex: "#06b6d4"),
        .init(key: "Primed",       hex: "#f97316"),
        .init(key: "Base Coated",  hex: "#eab308"),
        .init(key: "Detailed",     hex: "#84cc16"),
        .init(key: "Based",        hex: "#16a34a"),
        .init(key: "Done",         hex: "#22c55e"),
    ]
}
```

`DONE_STATES = ["Based", "Done"]` — port as `Pipeline.doneStates`.

Progress percentages are implicit: stage *i* of *n* stages = `i / (n-1)`. With 9 default
stages that yields 0%, 12.5%, 25%, … 100% (matches `docs/SCHEMA.md`).

---

## 2. Pipeline resolution

Mirror `resolvePipeline` and `getPipelineForArmy`:

```swift
enum Pipeline {
    /// Global pipeline = config.globalPipeline ?? DefaultPipeline, with hex sanitized.
    static func resolve(_ custom: [PipelineStage]?) -> [PipelineStage] {
        guard let custom, !custom.isEmpty else { return DefaultPipeline.stages }
        return custom.map { PipelineStage(key: $0.key, hex: safeColor($0.hex)) }
    }

    /// Per-army: army.customPipeline ?? global.
    static func forArmy(_ army: Army, global: [PipelineStage]?) -> [PipelineStage] {
        resolve(army.customPipeline ?? global)
    }
}
```

The caller passes `AppConfiguration.globalPipeline` as `global`. A convenience on a
config-reading helper can wrap this so views don't thread `global` everywhere.

---

## 3. State normalization (import)

Mirror `normalizeState` (`pipeline.js` 34–44). Used by CSV import (`08`):

- Trim input. Empty → first stage key.
- Case-insensitive match against pipeline keys → canonical key.
- No match → first stage key **plus a warning** `Unknown state "X" — using <first>`.

```swift
struct NormalizedState { let state: String; let warning: String? }
func normalizeState(_ raw: String, pipeline: [PipelineStage]) -> NormalizedState
```

Build a lowercase→canonical map from the pipeline (mirrors `buildStateCanonMap`).

---

## 4. Model count

Mirror `modelCount` (`members.js` 6–13). This is central to all progress maths.

```swift
enum ModelCount {
    /// Sum of all integer groups inside the FIRST (...) in the name, times qty.
    /// "Clanrats (5)" qty 2 → 10. "Reclusians + Memorians (x3 + x2)" qty 1 → 5.
    /// No parentheses, or no digits inside → qty (min 1).
    static func of(name: String, qty: Int) -> Int {
        let q = max(1, qty)
        // first (...) group:
        guard let inner = firstParenGroup(name) else { return q }
        let nums = inner.matches(of: /\d+/).map { Int($0.output)! }
        guard !nums.isEmpty else { return q }
        return nums.reduce(0, +) * q
    }
}
```

Match the JS regex semantics exactly: `/\(([^)]*)\)/` captures the first parenthesised
chunk; `/\d+/g` finds every digit-run inside it; sum × qty. **Test against the table in
`11`.**

---

## 5. Stage progress & ordering

```swift
extension Pipeline {
    static func index(of state: String, in pipeline: [PipelineStage]) -> Int? {
        pipeline.firstIndex { $0.key == state }
    }
    /// Fraction 0...1 for a single state.  (idx ?? 0) / max(n-1, 1)
    static func stageProgress(_ state: String, _ pipeline: [PipelineStage]) -> Double {
        let idx = index(of: state, in: pipeline) ?? 0
        let denom = Double(max(pipeline.count - 1, 1))
        return Double(idx) / denom
    }
    /// Next stage key after `current`, or nil if already last/unknown.  (mirrors nextPipelineState)
    static func next(after current: String, in pipeline: [PipelineStage]) -> String? {
        guard let i = index(of: current, in: pipeline), i < pipeline.count - 1 else { return nil }
        return pipeline[i + 1].key
    }
}
```

---

## 6. Model-weighted progress

This is the headline maths (`pipeline.js` 53–69). Progress is weighted by **model count**,
and squads contribute per-member.

```swift
extension Pipeline {
    /// Weighted progress contribution of ONE unit (NOT normalized): sum over models.
    static func unitWeightedProgress(_ unit: Unit, _ pipeline: [PipelineStage]) -> Double {
        if unit.hasSquadMembers {
            return Members.effectiveStates(of: unit)
                .reduce(0) { $0 + stageProgress($1, pipeline) }
        }
        return stageProgress(unit.state, pipeline) * Double(unit.modelCount)
    }

    /// Collection/army progress 0...1 = Σ unitWeightedProgress / Σ modelCount.
    static func progress(of units: [Unit], _ pipeline: [PipelineStage]) -> Double {
        let total = units.reduce(0) { $0 + $1.modelCount }
        guard total > 0 else { return 0 }
        return units.reduce(0) { $0 + unitWeightedProgress($1, pipeline) } / Double(total)
    }
}
```

Note: a squad member always weighs **1 model**, even though the unit's `modelCount`
might differ if the name encodes more than the member array length — but by construction
members are sized to `modelCount`, so totals reconcile.

---

## 7. Progress segments (the stacked meter)

Mirror `progressSegments` (`pipeline.js` 71–89). Produces the stacked bar shown on the
army card and the collection meter.

```swift
struct ProgressSegment: Identifiable {
    let key: String        // stage key
    let hex: String        // stage colour
    let pct: Double        // 0...100, share of total models in this stage
    var id: String { key }
}

extension Pipeline {
    static func segments(of units: [Unit], _ pipeline: [PipelineStage]) -> [ProgressSegment] {
        let totalModels = units.reduce(0) { $0 + $1.modelCount }
        guard totalModels > 0 else { return [] }
        var counts: [String: Int] = [:]
        for u in units {
            if u.hasSquadMembers {
                for st in Members.effectiveStates(of: u) { counts[st, default: 0] += 1 }
            } else {
                counts[u.state, default: 0] += u.modelCount
            }
        }
        // Emit in PIPELINE ORDER, skipping empty stages.
        return pipeline.compactMap { stage in
            guard let c = counts[stage.key], c > 0 else { return nil }
            return ProgressSegment(key: stage.key, hex: stage.hex,
                                   pct: Double(c) / Double(totalModels) * 100)
        }
    }
}
```

The rendered meter is a horizontal stack of coloured rectangles whose widths are the
`pct` values; a legend lists `swatch + key`. See `03` and `10`.

---

## 8. Advancing units ("→ Advance one step")

This is subtle — port `advanceUnitOneStep` from `render/armies.js` (228–242) carefully.

For a unit with **no** squad members:
- Compute `next = Pipeline.next(after: unit.state)`. If non-nil, set `unit.state = next`.

For a unit **with** squad members:
1. Advance the unit's own default `state` to its next stage (if any).
2. For **each** member, advance its **effective** state one step. After computing the
   member's next state, if that next state equals the unit's (new) default `state`,
   **clear** the member override (set member `state = nil`) so it inherits; otherwise set
   the member's explicit `state`.

This keeps members that "catch up" to the squad default from carrying redundant overrides.

```swift
static func advanceOneStep(_ unit: Unit, _ pipeline: [PipelineStage]) {
    let squadNext = next(after: unit.state, in: pipeline)
    if unit.hasSquadMembers {
        if let squadNext { unit.state = squadNext }
        for m in unit.members.sorted(by: { $0.index < $1.index }) {
            let cur = Members.effectiveState(of: unit, at: m.index)
            guard let n = next(after: cur, in: pipeline) else { continue }
            m.state = (n == unit.state) ? nil : n   // clear override if it now matches default
        }
        return
    }
    if let squadNext { unit.state = squadNext }
}
```

### "Will advance?" predicate
For bulk operations, a unit *can* advance if its squad default has a next stage **or** any
member's effective state has a next stage (mirrors the `squadNext || memberNext` checks in
`bulk-next` and `advanceVisibleUnits`). Provide:

```swift
static func canAdvance(_ unit: Unit, _ pipeline: [PipelineStage]) -> Bool
```

Used to (a) skip no-op units in bulk advance and (b) record undo only for units that change.

---

## 9. Where this is used

| Function | Used by |
|----------|---------|
| `progress`, `segments` | army card meter, collection meter, stats tiles (`03`); "Sort armies → Least complete" (`06`) |
| `next`, `advanceOneStep`, `canAdvance` | per-row → button, per-member → button, "Advance all in army", "Advance visible" (`03`) |
| `normalizeState` | CSV import (`08`) |
| `stageProgress` | unit/member state colour + any per-row progress hint |

---

## 10. Edge cases (must be covered by tests)

- Single-stage pipeline → `stageProgress` denominator clamps to 1; everything is 0% or
  100% by index 0.
- Unknown `state` not in the pipeline → treated as index 0 for progress (web `?? 0`).
- Unit with `modelCount == 0` is impossible (qty clamped ≥ 1; parentheses with no digits
  fall back to qty) — but `progress` guards `total > 0` anyway.
- Members array longer/shorter than `modelCount`: by invariant they're equal; segments use
  `members.count` for squads, `modelCount` for non-squads. Keep the invariant via resize
  (`04`).
