# 10 — Design System

Mirrors: `css/tokens.css`, `css/fonts.css`, `css/app.css`. The web has a deliberate
"grimdark codex / personal archive" aesthetic — warm gold + blood-red accents on near-black
(dark) or aged-parchment (light), with serif display type. The iOS app should evoke the same
mood while feeling native.

## 1. Colour tokens

Port `tokens.css` into `DesignSystem/Tokens.swift` as two palettes keyed by colour scheme.
Provide a `Color(hex:)` initializer (parses `#RGB/#RGBA/#RRGGBB/#RRGGBBAA`, matching
`safeColor` forms).

| Token | Dark | Light | Use |
|-------|------|-------|-----|
| `bg` | `#0b0c0f` | `#f4f1ea` | window background |
| `bg2` | `#101218` | `#ebe6dc` | secondary background |
| `surface` | `#15171e` | `#fffdf8` | cards |
| `surface2` | `#1b1e27` | `#f0ebe3` | nested surfaces, fields |
| `line` | `#2a2d38` | `#d4cfc4` | borders/dividers |
| `lineWarm` | `rgba(201,164,76,.22)` | `rgba(140,100,30,.25)` | gold hairlines |
| `ink` | `#e8e5dc` | `#1a1814` | primary text |
| `inkDim` | `#9a978c` | `#5c574e` | secondary text |
| `inkFaint` | `#65636b` | `#8a8478` | tertiary text |
| `gold` | `#c9a44c` | `#9a7428` | primary accent |
| `goldBright` | `#e6c878` | `#7a5a18` | hover/emphasis accent |
| `blood` | `#8c2b22` | `#a83228` | danger/destructive |
| `crestText` | `#0b0c0f` | `#fffdf8` | text on crest/accent fills |
| `chipOnText` | `#1a1407` | `#fffdf8` | text on selected chips |
| `err` | `#f87171` | `#dc2626` | error text |

The `surface` values **must** match `THEME_SURFACES` in the contrast audit (`07 §7`):
dark `#15171e`, light `#fffdf8`.

Background gradient & noise are nice-to-have flavour (web uses faint gold/blood radial
gradients + a noise overlay at `--noise-opacity`). Optional on iOS; a subtle gradient on the
root background is acceptable, but don't compromise legibility or performance.

Map to semantic SwiftUI roles where possible (e.g. `.tint(gold)`, destructive actions use
`blood`/`.red` role). Expose tokens via an `Environment` theme object or static `Color`
accessors that read the current `ColorScheme`.

## 2. Typography

The web uses three families (self-hosted): **Cinzel** (serif display — headings, crests,
stat values), **Barlow Condensed** (labels, eyebrows, chips, meta), **Barlow** (body/inputs).

On iOS, two acceptable strategies — **pick A for v1**:

- **A (recommended): native Dynamic Type.** Use the system font with a serif design for
  display (`Font.system(.title, design: .serif)`) to echo Cinzel, and the default/condensed
  system font for labels/body. This gives free Dynamic Type, Larger Accessibility Sizes, and
  zero bundle weight. Map the web type scale to text styles:

  | Web role | px | iOS text style |
  |----------|----|----|
  | App title (`h1`, Cinzel) | clamp 32–58 | `.largeTitle`, serif, bold |
  | Army name / stat value (Cinzel) | 18–28 | `.title3`/`.title2`, serif |
  | Section/eyebrow labels (Barlow Condensed) | 11–12, tracked, uppercase | `.caption`, uppercased, tracking |
  | Chips / meta (Barlow Condensed) | 12–13 | `.footnote`/`.caption` |
  | Body / fields (Barlow) | 14 | `.body`/`.callout` |

- **B: bundle the woff2/otf fonts.** Higher fidelity, but you must register custom fonts,
  scale them with Dynamic Type manually (`UIFontMetrics`/`.custom(_, size:relativeTo:)`), and
  carry licensing. Defer to a later polish pass.

All text must support Dynamic Type; never hard-code point sizes that ignore it.

## 3. Spacing, radius, elevation

Web radii cluster around 8–12 px (cards 12, buttons 8–10, chips 20 pill, crest 8, swatch
circle). Define a token scale:

```swift
enum Radius { static let chip = 20.0; static let card = 14.0; static let control = 10.0; static let small = 8.0 }
enum Spacing { static let xs=4.0; static let sm=8.0; static let md=12.0; static let lg=16.0; static let xl=24.0 }
```

Cards use `surface` fill, `line` hairline border, subtle shadow (dark) / soft shadow
(light). Keep it flat and codex-like — avoid heavy iOS-default grouped insets if they fight
the aesthetic, but `List`'s `.insetGrouped` is acceptable for forms/settings.

## 4. Core components (`DesignSystem/Components/`)

Reusable views mapping web CSS classes to SwiftUI:

| Component | Web analog | Notes |
|-----------|-----------|-------|
| `Chip(label, selected, dot?)` | `.chip` / `.chip.on` | pill; optional leading colour dot (faction); selected = gold fill, `chipOnText` |
| `StatTile(value, label, accent)` | `.tile` / `.tile.accent` | big serif value + condensed label; accent variant tints |
| `CrestBadge(text, color)` | `.crest` | rounded square, accent fill, `crestText`, ≤ 8 chars, serif |
| `ProgressMeter(segments, percent, label?)` | `.meter` / `.army-bar` | horizontal stacked colour bar; optional legend |
| `StateBadgePicker(state, pipeline)` | `.state-sel` | menu/picker tinted to the stage colour |
| `Swatch(hex)` | `.swatch` | filled rounded rect / circle |
| `Toast(message)` | `.save-toast` | bottom transient banner (`09 §6`) |
| `SectionLabel(text)` | `.filter-label` / `.eyebrow` | uppercased condensed caption |
| `GoldButton` / `DangerButton` | `.btn.gold` / `.btn-danger` | accent / blood styling |

The stacked **meter** is the signature element: a rounded container of width-proportional
coloured rectangles (`ProgressSegment.pct`), with rounded ends, and a wrap-around legend of
`Swatch + key` below for the collection meter.

## 5. Layout & adaptivity

- **iPhone (compact):** single column. Armies tab scrolls: stats grid (2–3 wide) → meter →
  search/actions → filters → army cards. Army card unit "table" becomes a stacked list of
  rows (the web uses a real `<table>`; on iOS use rows with aligned label/control pairs, not
  a literal grid, so it reflows under Dynamic Type).
- **iPad / regular width:** constrain content to a readable max width (~760–900pt) centered,
  or use a two-column layout (filters/stats sidebar + list) if desired. Not required for v1;
  a centered wide column is the minimum.
- Respect safe areas, support landscape, and keep tap targets ≥ 44pt.

## 6. Motion & feedback

- Honour **Reduce Motion** (web honours `prefers-reduced-motion`): gate non-essential
  animations behind `@Environment(\.accessibilityReduceMotion)`.
- Subtle transitions on state changes (meter width, row insert/remove). Use `.animation`
  with care so live note typing doesn't animate.
- Haptics on meaningful actions (advance, delete, import success) via
  `UIImpactFeedbackGenerator`/`.sensoryFeedback` — light touch, optional.

## 7. Accessibility (cross-cutting)

- Full **Dynamic Type** including accessibility sizes (test at XXXL).
- **VoiceOver**: every icon button labelled; meters expose a value summary; toasts announced
  as live regions; crest/swatch decorative elements hidden or labelled.
- **Contrast**: faction accents can be low-contrast on some surfaces (the contrast audit
  flags them, `07 §7`). When using an accent for *text* or essential UI, ensure ≥ 3:1 or
  pair with `ink`; the audit list informs which accents need a darker/lighter companion.
- **Colour is never the only signal**: pipeline state always shows its name, not just colour;
  "low" paint shows the LOW text badge; spearhead shows a star + accessible label.
- Support **Increase Contrast** and **Bold Text** environment values.

## 8. App icon & assets

- App icon: a heraldic/codex motif (e.g. a stylized crest in gold on near-black) — placeholder
  acceptable for v1; flag for design.
- Reuse `favicon.svg` motif as inspiration. Provide light/dark/tinted icon variants (iOS 18
  supports tinted icons).
