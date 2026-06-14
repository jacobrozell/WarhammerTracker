# 08 — Import, Export, Backup & Demo Data

Mirrors: `js/data/csv.js`, `js/data/schema.js`, `js/import/` (`index.js`, `registry.js`,
`muster-armies.js`, `muster-paints.js`), `js/data/export.js`, `js/data/sanitize.js`,
`js/data/demo.js`, and `docs/SCHEMA.md` (the authoritative column reference).

Three interchange formats, all preserved for parity:
1. **Armies CSV** — units/armies.
2. **Paints CSV** — paint inventory.
3. **JSON full backup** — everything incl. settings.

Plus shipped **sample CSVs** for the "Sample data" button.

---

## 1. CSV parsing & writing

Port `parseCSV` / `serializeCSV` / `escapeCSV` / `detectDelimiter` / `headerMap` /
`normalizeQty` / `normalizeBool` / `fileImportHint` from `js/data/csv.js` into
`DataIO/CSV/`. Key behaviours to preserve exactly:

- **BOM stripping**: drop a leading `﻿`.
- **Delimiter auto-detect** (`detectDelimiter`): inspect the first line; if tabs dominate →
  TSV, if semicolons dominate → `;`, else comma. Non-comma input is normalized to comma by
  re-quoting fields. (Mirrors csv.js 22–30.)
- **RFC-4180 quoting**: fields with `" , \n` are quoted; literal quotes doubled. The
  hand-rolled state machine in `parseCSV` (csv.js 31–51) must be reproduced (quoted fields,
  `""` escape, `\r` stripped, CRLF handling). **Port it as-is and cover with tests** rather
  than swapping in a clever regex.
- **Blank-row filtering**: drop rows whose cells are all whitespace.
- **`headerMap`**: lowercase/trim headers, locate required columns, return missing list.
- **`normalizeQty`**: empty → default (1); non-integer/negative → default + warning;
  `0` → default + "Qty cannot be 0" warning.
- **`normalizeBool`**: `yes/y/true/1` → true; `no/n/false/0` → false; empty → nil;
  else → nil + "Unrecognised boolean" warning.
- **`fileImportHint`**: `.xlsx`/`.xls` → the "open in Excel and Save As CSV (UTF-8)" error.

```swift
enum CSV {
    static func parse(_ text: String) -> [[String]]
    static func serialize(_ rows: [[String]]) -> String
    static func escapeField(_ s: String) -> String
}
struct ImportResult {                      // mirrors js ImportResult
    var ok: Bool
    var errors: [String]
    var warnings: [String]
    var stats: [String: Int]               // {"armies":N,"units":M} or {"paints":N}
    var armies: [ArmyDraft]?               // parsed (pre-insert) data
    var paints: [PaintDraft]?
    var replaced: String?
}
```

Parsing produces **plain value drafts** (`ArmyDraft`, `UnitDraft`, `PaintDraft`) — not
SwiftData models — so it can run off the main actor. Drafts are inserted into the context on
the main actor after the user confirms (§5).

## 2. File-type detection

Port `detectMusterArmies` / `detectMusterPaints` (schema.js). On import the app inspects the
header row:
- Contains `game` **and** `army` **and** `unit` → **armies** file.
- Contains `name` → **paints** file.

The web's import buttons are domain-specific (Import Armies vs Import Paints), so detection
mainly guards against importing the wrong file into a domain. Mirror the registry's behaviour
(`runImport(rows, ctx, expected)`): run the importer for the expected domain; if its
`detect` fails, return a clear "this doesn't look like a <domain> CSV" error.

## 3. Armies CSV — schema & import

Authoritative columns (from `docs/SCHEMA.md` and `ARMY_SCHEMA`):

| Column | Req | Notes |
|--------|-----|-------|
| `Game` | yes | game token |
| `Faction` | yes | faction name (alias-resolved for preset) |
| `Army` | yes | grouping key + display name |
| `Unit` | yes | unit/model name (may encode counts in parens) |
| `Qty` | no | integer, default 1 |
| `Source` | no | |
| `State` | no | pipeline stage (normalized), default first stage |
| `Spearhead` | no | boolean |
| `Notes` | no | |
| `Member` | no | 1-based model index for per-model rows |
| `MemberState` | no | per-model state override |
| `MemberNotes` | no | per-model notes |
| `Crest` | no | per-army crest override (≤ 8 chars) |
| `Color` | no | per-army accent hex override |

Port `importMusterArmies` (muster-armies.js) precisely:

1. Validate required columns; bail with error if missing.
2. Iterate data rows (track 1-based line numbers for warnings: `line = i + 2`).
3. Skip fully-empty `(army, unit)` rows; error on missing Army or missing Unit individually.
4. Warn on missing Game / Faction (non-fatal).
5. Group by `Army` (first-seen order). Game/Faction taken from the **first** row of each
   group; later mismatches produce warnings. Capture optional `Crest`/`Color` from the first
   row of each group (`_csvCrest` ≤ 8 chars, `_csvColor`).
6. Per row build a unit draft: `name`, `qty` (normalizeQty), `source`, `state`
   (normalizeState against the **active pipeline** in ctx), optional `spearhead`
   (normalizeBool → only set if non-nil), optional `notes`.
7. **Member handling** (the subtle part, muster-armies.js 92–129):
   - If a `Member` value is present but invalid (< 1 or non-numeric) → warning, push the unit
     as a normal row.
   - If valid (≥ 1): find an existing unit in the army matching `squadGroupKey` (`name`,
     `source`, `qty`, `spearhead` all equal — port from members.js 129–136); if none, this
     row becomes that unit. Ensure squad members sized to `squadSize`. If `Member` exceeds
     squad size → warning. Else set member `(MemberState normalized, MemberNotes)` at index
     `Member-1` (inherit-on-blank).
8. After grouping, for each army resolve the faction preset (warn once per unknown
   game+faction → fallback grey crest). Compute crest/colour: CSV `Crest`/`Color` override
   the preset; invalid `Color` (not `^#[0-9a-fA-F]{3,8}$`) → warning + preset colour.
   Set `crestOverride`/`colorOverride` on the army when CSV provided them.
9. Build `stats = {armies, units}`.

> On iOS, "resolve the active pipeline" = the **global** pipeline at import time
> (`AppConfiguration.globalPipeline ?? default`). Per-army custom pipelines aren't known
> until after grouping; the web also normalizes against the global pipeline at import. Keep
> that.

`squadGroupKey` is also used for the dedupe/merge in `03 §10`; share one implementation.

## 4. Paints CSV — schema & import

Columns (`PAINT_SCHEMA`, `docs/SCHEMA.md §2`): `Name` (req), `Type`, `Brand`, `Source`,
`Quantity`, `Notes`.

Port `importMusterPaints` (muster-paints.js):
1. Require `name`.
2. Per row: trim name (skip blank), type, qty (normalizeQty over `Quantity`), brand, source,
   notes. `swatchHex = PaintType.swatchHex(for: type)`.
3. **Merge duplicates by lowercased name** within the file: sum qty, adopt first non-empty
   notes, emit a "Merged duplicate paint" warning per merge.
4. `stats = {paints}`.

## 5. Import flow (replace / append)

Mirror `js/import/index.js` (`handleImportFile`, `processCSVText`, `confirmImport`,
`applyImport`).

1. User taps **Import** (replace) or **Append** for a domain, or drops/`.fileImporter`s a
   file. If a file is dropped without an explicit mode and data already exists, present a
   **Replace / Append / Cancel** choice (mirrors `importModeDialog`).
2. **Size guard**: reject files > `Limits.maxImportBytes` (8 MB) with the "File is too
   large…" message. Reject `.xlsx/.xls` via `fileImportHint`.
3. Parse off-main-actor → `ImportResult`.
4. If `ok` and the domain already has data, **confirm**:
   - Append → "Append to your current <domain> data (<existing summary>)?" with a preview
     line "Preview: <incoming summary>(<W warnings>)".
   - Replace → "Replace your current <domain> data…? Export first if you need a backup."
     (danger styling).
   - If domain is empty, skip confirmation.
5. **Apply** drafts to the SwiftData context:
   - **Armies replace**: delete all `Army` (cascade units/members), insert the parsed armies
     with fresh `sortIndex`/`order`.
   - **Armies append** (`appendCollection`): for each incoming army, if an army with the same
     name exists, append its units (renumber order); else insert the army. (Mirrors store.js
     184–191.)
   - **Paints replace**: delete all `Paint`, insert parsed.
   - **Paints append** (`appendPaints`): merge by lowercased name (sum qty, adopt notes if
     target had none); insert the rest. (Mirrors store.js 167–181.)
6. Show an **import results sheet** (`showImportResult`): title ("Armies imported" / "Paints
   imported" / "Import failed"), the stats, an expandable warnings list with a copy button,
   and what was replaced. Mirror the modal content semantics.

## 6. CSV export

Mirror `exportArmiesCSV` / `exportPaintsCSV` (data/export.js / import/index.js) and the
templates in `data/schema.js` / `data/export.js`.

- **Export Armies** → `warhammer_armies_<YYYY-MM-DD>.csv` with headers
  `Game,Faction,Army,Unit,Qty,Source,State,Spearhead,Notes,Member,MemberState,MemberNotes,Crest,Color`.
  - One row per unit; **one row per member** when the unit has members (each carries the same
    base fields plus `Member=i+1`, `MemberState`, `MemberNotes`).
  - `Spearhead` → "Yes"/"No"/"" (nil = empty).
  - `Crest`/`Color` = the army's resolved presentation (`07`).
  - Toast: "Armies exported — use Full backup for pipeline, theme & filters".
- **Export Paints** → `warhammer_paint_inventory_<date>.csv`, headers
  `Name,Type,Brand,Source,Quantity,Notes`.
- **Templates** (`downloadTemplate`): export the shipped 1-row template strings from the
  schemas.
- iOS delivery: use `.fileExporter` or a `ShareLink` writing a temp file. (No `<a download>`.)

## 7. JSON full backup & restore

Mirror `exportSnapshot` / `importSnapshot` / `previewBackup` (store.js) and
`parseBackup` / `sanitizeAppState` / `backupPreview` (sanitize.js).

### Format (keep web-compatible, version 3)
```json
{ "version": 3, "collection": [Army…], "paints": [Paint…], "settings": {…}, "exportedAt": "ISO" }
```
Define `Codable` DTOs (`Snapshot`, `ArmyDTO`, `UnitDTO`, `MemberDTO`, `PaintDTO`,
`SettingsDTO`) that match the web JSON shape **exactly** so backups round-trip between web
and iOS. Notably:
- Army DTO uses `army` (name), `game`, `faction`, `crest`, `color`, optional
  `crestOverride`/`colorOverride`, optional `pipeline`, `units`.
- Unit DTO: `unit`, `qty`, `source`, `state`, optional `spearhead`, `notes`, optional
  `members: [{state?, notes?}]`.
- Settings DTO mirrors `09`'s field list, including `armySort` value **"csv"** for import
  order (map to/from iOS `"import"`).

### Export
- Encode current state to the DTOs (resolve army crest/colour for the `crest`/`color` fields;
  include overrides separately). `exportedAt` = now (ISO 8601). Pretty-print.
- Filename `muster-roll-backup-<date>.json`.
- On success set `AppConfiguration.lastBackupAt = now` (the backup reminder, `09`) and toast
  "Backup exported (includes settings)".

### Restore (sanitization is mandatory)
Port `parseBackup` + `sanitizeAppState` (sanitize.js) faithfully into
`DataIO/Backup/Sanitizer.swift`. This is a **security boundary** — restore is the main
untrusted-input path. Enforce:
- Size ≤ 8 MB.
- Valid JSON object (not array).
- **Strict keys**: reject unknown top-level keys (only `version, collection, paints,
  settings, exportedAt` allowed).
- Caps: ≤ 500 armies, ≤ 500 units/army, ≤ 10 000 units total, ≤ 5 000 paints, ≤ 99 members,
  ≤ 30 pipeline stages. Over-cap → error (don't silently truncate at the validation step;
  but the mapping step also slices defensively, matching the JS which both validates and
  slices).
- String clamping: names/sources/states ≤ 500, notes ≤ 2000, crest ≤ 8 chars.
- `safeColor` every colour (army colour, pipeline hex, faction-override hex, paint swatch).
- Theme restricted to `dark|light|system`; sort/quickView restricted to their enums.
- Drop armies with empty name, paints with empty name (post-clamp).
- Provide `backupPreview` text: "N armies (M unit entries), P paints".

### Restore flow
- `.fileImporter` JSON → size guard → `previewBackup` (sanitize + preview). On failure toast
  the error. On success confirm ("Restore backup? Preview: … This replaces all armies,
  paints, and settings." — danger when data exists) then **replace everything**: wipe all
  models + config, insert sanitized state, recreate the singleton config from `settings`.
  Toast "Backup restored".

## 8. Demo / sample data

Mirror `data/demo.js`. The web `fetch`es the two sample CSVs from the server root. On iOS,
**bundle** `warhammer_armies.csv` and `warhammer_paint_inventory.csv` as resources
(`DataIO/Resources/`, copied from repo root) and load them via `Bundle.main`.

- "Sample data" action: if the user already has armies/paints, confirm "Load sample
  collection? This replaces your current armies and paints." (danger). Then run the armies
  CSV import (replace) and paints CSV import (replace) through the same pipeline (§5), and
  toast "Sample collection loaded".
- The sample files are the spec's canonical example data; keep them in sync with the repo
  copies. (They are also used to seed `previewContainer()` for previews/tests.)

## 9. Where the controls live

- Armies tab Import/Export menu: Import Armies, Append, Army Template, Export Armies.
- Paint tab Import/Export menu: Import Paints, Append, Paint Template, Export Paints.
- Global Settings/Data section: **Full backup** (export JSON), **Restore backup** (import
  JSON), **Sample data**, **Clear all data** (confirm "Delete all armies, paints, and
  settings…?" → wipe; toast "All data cleared"). Mirrors the masthead buttons in
  `index.html` / `app.js`.

## 10. Tests (see 11)
- CSV parser: quoting, embedded commas/quotes/newlines, BOM, CRLF, TSV/semicolon detection,
  blank-row filtering. Round-trip `serialize(parse(x)) == normalized x`.
- `normalizeQty` / `normalizeBool` / `normalizeState` edge cases.
- Armies import: grouping, first-row game/faction, member assignment + `squadGroupKey`
  merging, member-exceeds-size warning, crest/colour override + invalid colour warning,
  unknown-faction warning.
- Paints import: duplicate merge, blank-name skip.
- Export: member row fan-out, spearhead Yes/No/"", header order.
- Backup sanitizer: oversize, bad JSON, unknown keys, over-cap, string clamping, safeColor,
  theme/sort enum filtering, web↔iOS `csv`/`import` sort mapping. Round-trip a known web
  backup JSON and assert the resulting models.
