# Icon colours: plan

Each clue gets an icon colour, like folder colours on the Mac. Default (dark grey, light grey in dark mode) is the default, and five colours are available: blue, red, yellow, green and purple.

- **Mockup:** [Clue — icon colours mockup](https://www.figma.com/design/5YjayiuBapxuKO45bq0JMF) (Figma, Noon drafts). Its colours are bound to variables that copy Hewar's `Colors` collection.
- **UI:** both options from the mockup:
  - Option A: a colour row in Choose Icon.
  - Option B: colour dots in the long-press menu.

## 1. Colours (from Hewar's colour system)

Every value is a Hewar token, and blue is the old default colour. Where a colour's main shade is too pale on the light background, the light theme uses a deeper step of the same colour. The goal is at least the contrast today's blue icons have (2.5:1 on `charcoal-50`).

| Stored value | Name shown | Icon (light) | Icon (dark) | Tile (light) | Tile (dark) |
|---|---|---|---|---|---|
| *(none)* | Default | Charcoal-500 `#5C5C5E` | Charcoal-100 `#E5E5E8` | Charcoal-100 | Charcoal-700 |
| `blue` | Blue | Ocean-300 `#669DF2` | Ocean-300 | Ocean-50 | Ocean-900 |
| `red` | Red | Coral-400 `#FF6464` | Coral-400 | Coral-50 | Coral-900 |
| `yellow` | Yellow | Yellow-300 `#FFE472` | Yellow-400 `#FFDC49` | Yellow-50 | Yellow-900 |
| `green` | Green | Green-700 `#1BA546` | Green-600 `#2CC75C` | Green-50 | Green-900 |
| `purple` | Purple | Lilac-400 `#796AD1` | Lilac-400 | Lilac-50 | Lilac-900 |

- Each name is stored, not its colour code, so the shades can change later without touching saved data.
- An unknown value (from a newer app version) shows as grey.
- Filter chips keep neutral icons (charcoal, or white in dark mode); only clues show their colour.

## 2. Data

### Supabase: new migration `add_icon_color_to_items`

- Add `icon_color text null` to `items`, with a check that it is one of `blue`, `red`, `yellow`, `green` or `purple`. `null` means the default grey, which is never stored.
- `redact_deleted_items`:
  - Add `icon_color = null` to the tombstone rule and to its check constraint.
- `sync_item` needs to change in four places:
  - **Deletes:** set `proposed.icon_color := null`.
  - **Insert:** include `icon_color`.
  - **Update:** `icon_color = case when p_item ? 'icon_color' then proposed.icon_color else saved.icon_color end`.
    - This is the key point. The Flutter app, and older native builds, send payloads without the field. A plain `icon_color = proposed.icon_color` would wipe the colour every time they save. With this rule, a payload without the field keeps the server's value.
  - **Unchanged-retry comparison:** add `icon_color`, using the same "missing means keep" rule.

### Local databases

- iOS/Mac (GRDB, `ClueDatabase.swift`) and Android (`ClueDatabase.kt`) each need:
  - A new migration that adds `icon_color TEXT` to `items`.
  - An `iconColor: String?` field on `Item`.
  - The new field in the wire format, both encode and decode (`WireFormat.swift`, `WireFormat.kt`).
- Clients send the field on every save once they know about it.
- Changing the colour counts as an edit: it bumps `updated_at`, marks the clue for sync and goes through the existing conflict handling. It does not move the clue in the list.
- The Flutter legacy import brings clues in as grey.

### Backup

- `NoteBackup` export writes `icon_color` when the colour isn't grey.
- Import reads it if present, and treats it as grey when missing or unknown.
- The format stays `version: 1`, because older readers ignore unknown keys.
- `sync-protocol.md` gets the new column, the tombstone rule and the backup field.

## 3. Shared code (ClueKit and Android `core`, same rules)

- `IconColor` enum: `grey, blue, red, yellow, green, purple`, plus `stored: String?` and `init(stored:)`. An unknown or missing value is grey (stored as null).
- `IconColor.name` for labels and accessibility.
- `ItemStore.setIconColor(id:, color:)`: a single write that updates `updated_at` and the sync status.
- Tests:
  - Round trips through the wire format, backup and the local database.
  - Unknown values read as grey.
  - Deletes clear the colour.
  - A payload without `icon_color` keeps the stored colour. This one is a SQL test in `supabase/tests`, run by the existing database workflow.

## 4. App UI (iOS, Mac and Android, same design)

- **Palette:** `Palette.iconColor(_:dark:)` and `Palette.iconTile(_:dark:)` in `Theme.swift` and `Theme.kt`, built from the Hewar steps above. Add the missing Hewar steps as named colours, following the existing `ocean50…ocean900` style.
- **Rows, note screen, detail header:** the icon uses the clue's colour. Nothing else in the row changes.
- **Filter chips:** neutral icons, like before colours. Long press a chip to filter by colour.
- **Option A, Choose Icon:**
  - A "Colour" row under the search field with 6 dots and small names, the picked one bold in its colour.
  - The icon grid and the selected tile preview in the picked colour.
  - Picking a colour alone doesn't close the sheet; picking an icon saves both.
  - A new clue started from a filter chip starts with that chip's icon and the chip's colour.
- **Option B, long-press menu:**
  - The same dots row at the top of the existing menu.
  - On iOS, that's the context menu. A row of dots doesn't fit a native menu, so it's a custom preview-style menu like the mockup, or a "Colour" submenu with the 6 options as a fallback.
  - On the Mac, a "Colour" submenu with coloured circles, like Finder tags.
  - On Android, the existing custom menu gets the dots row.
  - Tapping a dot recolours the clue at once, with a light haptic, and closes the menu.
- **Accessibility:** each dot is a button named after its colour ("Green, selected"), and colour is never the only way to tell clues apart.

## 5. Everywhere else the icon shows

- iOS widgets (`ClueWidget`, `NoteWidget`): add the colour to the widget snapshot and tint icons with it.
- Android Glance widgets (`WidgetDataStore`, `WidgetParts`): the same.
- Mac menu bar list: the native Mac app has none yet; tint its icons when it's added.
- The share extension and new-clue screens start with grey.

## 6. Order of work

1. **Server first:** run the migration and the new `sync_item`, with its SQL tests. It's safe for the Flutter app and current builds, because they never send the field.
2. **Shared code:** `IconColor`, the local migration, the wire format and backup, with their tests, in ClueKit and core.
3. **Palette and display:** colours in rows, the note screen, chips, widgets and the menu bar. Nothing can set a colour yet, so nothing visibly changes.
4. **Option A:** the colour row in Choose Icon.
5. **Option B:** the long-press colour dots.
6. **Check:** light and dark on iPhone, Mac and Android. Make sure the Flutter app editing a coloured clue keeps its colour.

## 7. Decisions

Built with the proposed defaults: chips take the most recently edited clue's colour; on iOS and the Mac the existing custom menu gets the dots row (one menu on every platform); dark tiles aren't used yet, since rows show the icon without a tile.

### Still open

- **Filter chip colour rule:** most recently edited (proposed), or always neutral.
- **iOS long press:** a custom menu like the mockup, or a native context menu with a Colour submenu (simpler, more native).
- **Dark tiles:** the 900 steps (Green-900 especially) look strong in dark mode. The 900 step at about 60% opacity would be calmer.

## 8. Turning on sync

- Until the migration runs, the server drops `icon_color`. Clients keep their own colour when a reply has no `icon_color` key, so colours stay on each device but don't reach others.
- After it runs, the first reply or download that includes `icon_color` makes each client queue its coloured notes to upload once (`ItemStore.requeueColorsOnce`, remembered per account in `app_meta`). Colours picked before the migration then reach the other devices.
- The migration is safe to run more than once, and on a database without `items_deleted_metadata_only` (it only updates that rule where it already exists).
