# PRD: Lists

**Status:** Draft for review · **Date:** 2026-12-05 · **Next:** Figma, then build

## 1. Problem

Many clues are really several separate values: a flight number and booking code, a building, flat and gate code, a set of reply snippets, a shopping list, a few promo codes. Today they go into one text field, so copying one value means opening the note, selecting part of the text and copying it by hand. The one-tap copy on the home card copies the whole blob, which is wrong for these notes.

## 2. Goal

Let a clue hold a **list of short items**, each with an optional label and its own copy button, so any single value is one or two taps from the home screen.

### Success looks like

- Making a list takes one tap from the new-clue screen.
- Copying one item of a list from the home screen takes two taps (open menu, tap item).
- No data loss across devices (iOS, macOS, Android, and Windows later).

### Non-goals (v1)

- Checklists / marking items used. Planned in 11.2.
- Hiding sensitive values (dots). Planned in 11.1.
- Nested lists, rich text, per-item icons or colours.
- The Flutter app. It is being removed (native iOS, macOS and Android now; a native Windows app later), so it gets no list support and no compatibility work.

## 3. Users and examples

Lists are for anything that is a handful of separate values you want to read or copy one at a time.

| Area | Examples |
|---|---|
| Travel | **Flight** `EK 202` · **Booking** `XK9P2L` · **Seat** `34A` · **Gate** `B12`; hotel room, parking level and spot, car rental confirmation |
| Places and access | **Building** `Tower 3` · **Flat** `1204` · **Gate code** `4471`; locker number, Wi-Fi network and key |
| Shopping and errands | `Milk` · `Eggs` · `Bread`; pharmacy list, sizes to remember (filter, bulb, shoe sizes per kid), gift ideas |
| Packing and events | packing list, things to bring, guest list |
| Snippets | canned replies, email sign-offs, hashtag sets, addresses to paste into forms |
| Codes | promo codes, gift card codes, licence keys, order and tracking numbers, 2FA backup codes |
| Work | meeting ID + passcode, server IP + port, staging and production URLs, invoice numbers |
| Money | account name · IBAN · SWIFT for a transfer, reference number |
| Health | medicines and doses, doctor and phone, insurance policy number |
| Contacts | plumber, electrician, building security, each with a number to copy |
| Learning | word + translation pairs |
| Logins | username + password (one case among many) |

### Patterns behind these

| Pattern | Looks like | What it needs |
|---|---|---|
| **Record** | a few labelled fields (trip, address, transfer, meeting) | labels; Copy All as `Label: value` lines |
| **Collection** | many unlabelled items (shopping, packing, codes) | fast entry with Return; no labels; Copy All as plain lines |
| **Snippet bank** | longer, sometimes multi-line values (replies, addresses) | values that wrap and can hold line breaks; copying one is the main action |
| **Use once** | codes or items that get used up (backup codes, gift cards, groceries) | marking an item done/used (post-MVP, 11.2) |

Design consequences:

- Labels stay optional and secondary. An unlabelled list (shopping, codes) must look as good as a labelled one.
- Values must allow line breaks (addresses, snippets). Return makes a new row; Shift-Return / a "new line" key adds a line break inside the value. Pasted multi-line text is split into items (4.2).
- Sensitive values aren't only passwords: door codes, IBANs, policy numbers and backup codes too (see 11.1).

## 4. User experience

### 4.1 Creating a list (note screen)

- A **Text | List switch** (two grouped buttons) sits at the bottom of the text area, centred (the area circled in the reference screenshot), above the keyboard. Each button has an icon and a label; the selected one is filled with the accent colour (like the selected filter chip on Home), the other is plain. **Text** is selected by default.
- Tapping **List** turns the text area into a list:
  - Empty note: **3 empty item rows**, focus on the first value (which shows the "Label" placeholder above it).
  - Note with text: each non-empty line becomes an item (up to the limit). A line shaped `Label: value` becomes label + value.
- **List** is now selected; tapping **Text** turns the list back into text using the plain-text form in 6.2 (one item per line). Tapping the button that is already selected does nothing.
- The parent **icon** and **title** stay where they are today (Add Icon / Add Title) and apply to the whole list.

**Conversion rules**

- `Label: value` is parsed **only** in Text → List, and **only** when the user taps **List** in the switch, so they see the result straight away and can fix it (or undo).
- List → Text just writes the plain-text form; it parses nothing.
- Converting there and back is **not** guaranteed to give the same result. An unlabelled value such as `Gate: B12` or `10: 30` turns into a label on the way back, and a label containing `: ` splits in the wrong place. This is accepted because the user sees it happen.
- Nothing else ever parses text into a list: not sync, not search, not widgets, not import.
- No text is ever dropped in either direction.

### 4.2 An item row

```
┌──────────────────────────────────────────┐
│ Label                               ⧉   │  ← label (optional, small, 13 pt; only while editing this row, or once filled)
│ Enter item                              │  ← value (16–18 pt, follows text size)
└──────────────────────────────────────────┘
```

- **Label**: optional, a small text field above the value. A row without a label shows only its value. The row being edited shows a faint **"Label"** placeholder above the value, so the field appears the moment the user starts typing in a row; there is no separate "Add label" button. Leaving the row with the label empty hides the field again. (Chosen from six options explored in Figma, "label options" section.)
- **Value**: the main content of the item. Wraps, and can hold line breaks (Shift-Return / a "new line" key) for addresses and snippets.
- **Pasting several lines** into a value splits them into items automatically: the first line goes into the current item, each further line becomes a new item below it (`Label: value` is not parsed). One undo puts the pasted text back into the single item, unsplit. Blank lines are skipped; the 50-item limit applies, with any overflow kept in the last item.
- **Copy icon** on the right of every row: copies the value only (not the label), haptic + toast "Copied <label>" or "Copied to clipboard!" when there is no label. Hidden while the value is empty.
- **Return** in a value moves to the next row, creating one if it is the last.
- **Backspace** in an empty row with an empty label deletes the row and moves focus to the end of the previous one.
- **Swipe left** on a row deletes it (on Mac, a right-click menu; on Android, swipe too).
- **"+ Add item"** row below the last item.
- **Reorder** with a drag handle that shows on each row in edit mode (not long-press, which clashes with scrolling and text selection).
- Limits: up to **50 items**; label up to 40 characters; value has the same limit as note content today.

### 4.3 Saving

- Rows with an empty value and empty label are dropped on save.
- Rows with a label but no value are kept (templates such as "Flat / Gate code" to fill in later). They have no copy icon and are left out of the card text and the copy menu.
- Values are never trimmed (a code or password may start or end with a space); a value of only whitespace counts as empty.
- A list needs at least one non-empty item to be saved, the same rule as text notes needing content.
- A list left with exactly one item stays a list (the user chose list mode).

### 4.4 Viewing an existing list (note screen, not editing)

- Items are shown read-only, each with its copy icon.
- The bottom **"Copy Text"** button becomes **"Copy All"**, copying the plain-text form (6.2).
- Tapping into any item enters edit mode, as tapping the text does today.

### 4.5 Home card

- Text note: unchanged (copy icon copies the content).
- List note with **2 or more items**: the copy icon is replaced by a **copy-list control**: copy icon, the **number of items as a small plain digit** (regular weight, grey, no background), then a chevron-down.
- List note with **1 item**: plain copy icon, no count or chevron. Tapping it copies that item directly, like a text note.
- The card's line shows the title. With no title it shows the item values joined by commas, cut off with an ellipsis where the line ends: `Milk, Eggs, Bread…`.
- Tapping the copy-list control opens a **dropdown menu** just below the card (or above it near the bottom of the screen), in the existing glass menu style (`NativeMenus`). The menu is **as wide as the card** and lines up with its edges.
  - One row per item: label above in small grey text (if any), value truncated to one line, copy icon at the far right of the row.
  - The whole row is the tap target, not just the icon. Tapping anywhere on a row copies that value, plays the copy haptic, shows the toast and closes the menu.
  - A last row **"Copy All"** separated by a divider.
  - More than ~8 items: the menu scrolls.
- Tapping the rest of the card opens the note, as today.
- Archive cards keep having no copy control.

### 4.6 Other surfaces

| Surface | Behaviour |
|---|---|
| Search | Matches titles, labels and values. |
| iOS / Android widgets | Show the title and the items as lines; tapping opens the note. |
| macOS menu bar | A list note opens a submenu of its items; clicking one copies its value. |
| Share extension | Unchanged: creates text notes. |
| Context menu (pin, archive, colour, delete) | Unchanged. |
| Backup export/import | Includes the list (6.4). |

## 5. Platforms and order

1. Supabase migration + `ClueKit` (database, sync, backup) with tests.
2. iOS app.
3. macOS app (including menu bar submenu).
4. Android native (Compose) app and widgets.

Every screen follows the same design on all three, matching the Figma file. The Windows app, when built, follows the same spec.

## 6. Data and sync

### 6.1 Model

New nullable column **`list_items`** (JSON) on the local `items` table and `public.items`:

```json
[
  {"id": "7f3c…", "label": "Flight",  "value": "EK 202"},
  {"id": "a91e…", "label": "Booking", "value": "XK9P2L"},
  {"id": "c02b…", "label": null,      "value": "Window seat"}
]
```

- `null` means a text note. A JSON array means a list note.
- `id` is a client-generated UUID per item (stable keys for editing and reordering).
- Server check constraint: an array of at most 50 objects with string `value` and string-or-null `label`; null on tombstones (added to `items_deleted_metadata_only`).

### 6.2 Plain-text form in `content`

For a list note, `content` always holds a plain-text rendering, written on every save:

```
Flight: EK 202
Booking: XK9P2L
Window seat
```

One item per line, `Label: value` when there is a label. Trimmed at both ends and written with `\n` line endings only, so every platform produces exactly the same text (pinned by shared fixtures). This keeps search (`search_content`), widgets that don't know about lists, "Copy All" and backups working with no extra code. `list_items` is the only source of truth. `content` is always derived from it, never edited directly for a list note, and `list_items` is never rebuilt from `content`.

### 6.3 Sync

- `list_items` is one more column of the note: every client sends it on every save (null for text notes), and it follows the existing revision, conflict and pull rules unchanged.
- Conflict copies carry `list_items`. Pulled rows replace it like any other column.
- No compatibility rules for the Flutter app: it is being removed and gets no list support.
- Fixtures in `docs/native-migration/fixtures/` gain cases for all of the above; `sync-protocol.md` documents the column.

### 6.4 Backup

`clue-notes` v1 gains an optional `list_items` on each note (written only for lists). Importers without list support still get `content`. Import of a malformed `list_items` falls back to a text note.

## 7. Edge cases

- Converting text with more than 50 lines to a list: the first 49 lines become items and the rest go into item 50 joined by newlines (no text dropped).
- A value containing a line break (Shift-Return): kept inside the item; the plain-text form puts it on continuation lines. On the card it shows as a space.
- `Label: value` parsing on conversion only splits on the first `: ` and only when the label part is 1–40 characters with no newline.
- Undo after delete restores the list exactly (soft delete already keeps the row).
- Text size setting scales item values and labels like note text.
- Dark mode, RTL text and Dynamic Type as for existing note text.

## 8. Analytics (if/when added)

None today; the app has no analytics. If added: share of new notes that are lists, and copy taps from the list menu vs opening the note.

## 9. Open questions

1. **Menu bar submenu** on macOS in v1, or later?
2. **Copy All format:** `Label: value` lines for everything, or plain lines (or bullets) when no item has a label?
3. **Widgets:** how many items fit per widget size, and does the rest show as "+N more"?

Decided: hidden values are post-MVP (11.1); card text is the title, or the values joined by commas (4.5); Flutter gets no support (2); the mode control is a Text | List switch, not a single toggle (4.1).

## 10. Acceptance criteria

- [ ] New clue → tap List in the Text | List switch → 3 empty rows; type, Return creates rows; save works.
- [ ] Each row has an optional label and a copy button that copies the value only.
- [ ] Rows can be reordered with the drag handle and deleted by swiping.
- [ ] Text → List and List → Text never drop text (the result may differ, see 4.1).
- [ ] Home card shows copy + count digit + chevron for 2+ items, a plain copy for 1 item; menu copies single items and Copy All.
- [ ] An untitled list's card reads `Milk, Eggs, Bread…`.
- [ ] Pasting several lines splits them into items; one undo joins them back.
- [ ] Search finds labels and values.
- [ ] List syncs between iOS, Mac and Android.
- [ ] Backup round-trips lists; older backups import unchanged.
- [ ] All existing and new sync fixtures pass on ClueKit and Android.

## 11. Post-MVP features

### 11.1 Secret items (sensitive values)

**Why.** Lists split notes into single values, and many of those values are sensitive: door and gate codes, IBANs, policy numbers, 2FA backup codes, licence keys, passwords. The MVP exposes them in several places:

- **Visible on screen.** The home card shows the item values when a list has no title, and the copy dropdown shows every value in plain text. Widgets and the Mac menu bar would show them too, including lock-screen widgets. A text note only shows one line on its card, but lists make it much more likely that a password is sitting in plain view.
- **Clipboard leaks.** On iOS a copy can travel to the Mac through Universal Clipboard and stays until something else is copied. Android 13+ shows a preview of what was copied unless the copy is marked sensitive. Mac clipboard history managers keep copies too.
- **No end-to-end encryption.** Values are stored as plain text in Supabase, and the app lock is optional. Making sensitive values easier to store carries some responsibility.

**Proposal.** An item can be marked **secret**:

- Shown as dots everywhere: note screen (tap or hold to reveal), home card, copy dropdown, widgets, Mac menu bar. Hidden from VoiceOver/TalkBack until revealed.
- Copying a secret item is **local-only** (no Universal Clipboard), **expires after about 90 s**, and on Android is flagged sensitive (`ClipDescription.EXTRA_IS_SENSITIVE`) so the clipboard preview hides it.
- A secret item is never used as the card's preview text.
- Data: an optional `"secret": true` on the item in `list_items`. The plain-text form in `content` still includes the value, so search and Copy All keep working. Hiding it there too is a separate decision to make with this feature.

**Effort.** Small, relative to the safety gained. A candidate to pull into the MVP if time allows.

### 11.2 Done / used items

**Why.** Shopping, packing and to-bring lists get ticked off; backup codes, gift cards and promo codes get used up.

**Proposal.** An item can be marked done: struck through and dimmed, moved below the others (or left in place, to decide), still copyable. A "Clear done" action removes them. Data: an optional `"done": true` on the item; the plain-text form could show it as `✓ value`.
