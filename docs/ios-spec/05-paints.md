# 05 — Paint Rack Tab

Mirrors: `js/render/paints.js`, `js/core/source-match.js`, `#tab-paints` markup, and the
`DEFAULT_PAINT_TYPES` map in `constants.js`.

The second top-level tab. A grid/list of paint cards with type/brand/stock filters, CRUD,
source linking back to the Armies tab, and filter-scoped stats.

```
PaintRackScreen
 ├─ Paint stats (3 tiles)             → §5
 ├─ Search field                      → §4
 ├─ Filters bar (Type / Brand / Stock)→ §3
 └─ Paint grid (PaintCard)            → §2
```

## 1. Paint types & swatches

Port `DEFAULT_PAINT_TYPES` (constants.js 36–45). These drive the swatch colour and the Type
picker:

```swift
enum PaintType {
    /// Ordered list for the Type picker. "" = blank/uncategorised first.
    static let known = ["", "Base", "Shade", "Technical", "Speedpaint",
                        "Speedpaint Metallic", "Medium", "Primer", "Basing"]
    static let swatch: [String: String] = [
        "Base": "#7a7a7a", "Shade": "#3a2c1c", "Technical": "#5a5550",
        "Speedpaint": "#888", "Speedpaint Metallic": "#9a9da1",
        "Medium": "#d9d4c8", "Primer": "#6b6b6b", "Basing": "#6b7a3a",
    ]
    static func swatchHex(for type: String) -> String { swatch[type] ?? "#777" }
}
```

The Type picker offers `known` ∪ any custom types already present in the user's paints
(mirrors `paintForm` building `types`). Unknown/blank type → swatch `#777`.

`swatchHex` is computed on create/edit/import and **stored** on the `Paint` (so a future
custom-swatch feature can diverge), exactly as the web stores `swatch`.

## 2. Paint card (`PaintCard`)

Mirror the card markup (render/paints.js 189–211). A card in a responsive grid (2 columns
compact, more on iPad — use `LazyVGrid` with adaptive columns ~min 160pt):

- **Swatch** — a filled rounded rect using `Color(hex: swatchHex)`.
- **Name** (bold). If `low`, append a small **LOW** badge.
- **Meta line** — `type · brand · source`, omitting blanks. The **source** is a tappable
  chip; tapping it deep-links to the Armies tab filtered by that source (§6). The source
  chip shows the linked unit count in parens when > 0: `"Skaventide (4)"`.
- **Notes** — secondary text if present.
- **Qty badge** — `×N` shown only when `qty > 1`.
- **Actions** — ✎ Edit, ✕ Delete (swipe actions + context menu on iOS).
- Card has a subtle "low" styling treatment when `low` (e.g. amber border).

## 3. Filters bar

Mirror the paint filters (render/paints.js 122–147):

- **Type** chips: `All` + distinct non-empty types present. Single-select.
- **Brand** chips: `All` + distinct non-empty brands, sorted. Single-select.
- **Stock** chip: **Running low** toggle (`lowOnly`).

The web keeps these in memory only; we persist them on `AppConfiguration`
(`paintTypeFilter`, `paintBrandFilter`, `paintLowOnly`) for nicety. Provide a Clear filters
affordance via the filtered-empty state.

## 4. Search

Mirror `paintSearch` (debounced 200 ms). Haystack per paint:
`name + type + brand + source + notes` (lowercased contains). Use `.searchable` or a custom
field.

## 5. Stats (filter-scoped)

Mirror the paint stats (render/paints.js 229–239). Three tiles; over filtered set when any
filter/search is active (label gets `(filtered)`), else over all paints:

| Tile | Value |
|------|-------|
| Distinct Paints | `rows.count` |
| Total Pots | `Σ qty` (**accent** tile) |
| Types | distinct non-empty `type` count |

`paintFiltersActive()` = type ≠ All ∨ brand ≠ All ∨ non-empty search ∨ lowOnly.

## 6. Source ↔ Armies linking

Mirror `source-match.js` + the `muster:filter-source` custom event + `onPaintSourceClick`.

### 6.1 Fuzzy matcher
Port `sourcesMatch(a, b)` from `js/core/source-match.js` (read it; it splits on `+`, trims,
and does case-insensitive substring matching both directions). Used to count how many units
a paint's source links to:

```swift
enum SourceMatch {
    /// True if paint source and unit source overlap (web sourcesMatch semantics).
    static func matches(_ paintSource: String, _ unitSource: String) -> Bool { … }
}
```

`linkedUnitCount(for: paint.source)` = number of units across all armies whose `source`
`SourceMatch.matches` the paint source (mirrors `unitsForSource`).

### 6.2 Tap behaviour
Tapping a paint's source chip:
1. Switches the selected tab to **Armies**.
2. Applies a source filter on the Armies tab, choosing the best matching unit source via the
   same fuzzy logic, and resets game/faction/quickView (mirrors `applySourceFilterFromPaint`,
   render/armies.js 973–987).
3. Shows toast "Filtered armies by source".

Implement cross-tab communication by writing the chosen `sourceFilter` into
`AppConfiguration` (or a shared `@Observable` UI coordinator) and switching the tab
binding — not a `NotificationCenter` event, but the effect is identical to the web custom
event.

## 7. CRUD

Mirror `addPaintFlow` / `editPaintFlow` (render/paints.js 70–114). A single
`AddEditPaintSheet` form with fields:

| Field | Control | Notes |
|-------|---------|-------|
| Name | text (required) | unique case-insensitively; reject dup with toast |
| Type | picker (`known` ∪ existing) | drives swatch |
| Brand | text | |
| Source | text | |
| Quantity | number, min 1 | clamp ≥ 1 |
| Running low / need more | toggle | sets `low` |
| Notes | text | |

- **Add**: insert if name not taken; toast "Paint added" / "A paint with that name already
  exists".
- **Edit**: update; if rename collides with another paint, reject (toast "Could not save —
  duplicate name?"). Recompute `swatchHex` from the (possibly new) type.
- **Delete**: confirm "Remove paint "X"?"; toast "Paint removed".

## 8. Empty & filtered-empty states

Mirror render/paints.js 150–187:
- **No paints**: title "No paints yet", body mentioning `warhammer_paint_inventory.csv`,
  template, and sample collection; buttons **Import Paints CSV**, **Download template**,
  **Add paint**; accept dropped CSVs.
- **No matches**: title "No matching paints", **Clear filters** button.

## 9. Accessibility
- Swatch is decorative; the card's label conveys name/type/brand.
- Source chip: label "Filter armies by source \(source), \(n) linked units".
- LOW badge announced as part of the name label.
