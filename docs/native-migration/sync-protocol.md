# Sync protocol

How a Clue client keeps its local SQLite copy of `items` in step with Supabase. The fixtures in [fixtures/](fixtures/) pin the exact behaviour and are the reference; every client must pass them. The rules were first written in the Flutter app (`lib/core/sync/` and `lib/core/database/database.dart`, at the git tag `flutter-final`).

## Server side (unchanged)

Defined in `supabase/migrations/`.

- `public.items` has the note fields plus `revision` (bigint) and `sync_cursor` (bigint).
- Clients may only `select` their own rows (RLS on `user_id = auth.uid()`). Every write goes through the `sync_item(p_item jsonb, p_expected_revision bigint)` RPC.
- A trigger adds 1 to `revision` on every update.
- Every insert or update gets a new `sync_cursor` from one global sequence. Writes are serialised per account with an advisory lock, so a client never sees a higher cursor while a lower one is still uncommitted.
- Deleted rows are kept as **tombstones**: `deleted_at` is set, title and content are `''`, `icon`, `icon_color` and `archived_at` are null, the flags are false, and `created_at = updated_at = deleted_at`. A check constraint enforces this.

### `sync_item` outcomes

| Situation | Response |
|---|---|
| `p_expected_revision` is null and the id is new | `{"outcome":"saved","item":row}` (insert) |
| The row matches what was sent (a retry after a lost response) | `{"outcome":"saved","item":row}` |
| `revision` ≠ `p_expected_revision` | `{"outcome":"conflict","item":current_row}` |
| No row with that id for this account | `{"outcome":"missing"}` |
| Otherwise | update, then `{"outcome":"saved","item":row}` |

A delete is sent as `{id, user_id, deleted_at}`. The server turns it into a tombstone.

## Local model

One row per note, keyed by `id` (UUID v4 generated on the client):

`id, user_id (null = guest), title, content, search_title, search_content, icon, is_pinned, show_in_menu_bar, show_archived_in_menu_bar, created_at, updated_at, deleted_at, archived_at, server_revision, sync_status, icon_color`

`icon_color` is `blue`, `red`, `yellow`, `green` or `purple`; null is the default grey, and an unknown value reads as grey. Native clients send `icon_color` on every live save (null for grey). A payload without the key, as the Flutter app sends, keeps the colour already on the server (see `icon-colors.md`).

- `sync_status` is `synced`, `pending_insert`, `pending_update` or `pending_delete`. Anything other than `synced` is queued for upload.
- `server_revision` is the server revision this local version is based on. It is null for a note the server has never acknowledged.
- `search_title` and `search_content` are the lowercased title and content, used for substring search. They must be rewritten on **every** write, including conflict copies.
- Local deletes are soft: set `deleted_at = updated_at = now` and `sync_status = pending_delete`. Content stays locally until the server acknowledges, so undo can restore it.
- Guest notes (`user_id` null) never sync. They are deleted for real, and can be imported into an account, which sets `user_id`, `updated_at = now` and `pending_insert`.
- A per-account checkpoint (`item_sync_checkpoints.cursor`, default 0) records the last `sync_cursor` applied.

Queries for display always filter by the current account (or `user_id IS NULL` in guest mode) and hide rows with `deleted_at` set. Active notes sort by pinned first, then `created_at` descending. Archived notes sort by `archived_at` descending. The menu bar shows non-archived notes with `show_in_menu_bar`, plus archived notes with `show_archived_in_menu_bar`.

## One sync pass

Run only when an account is signed in. Steps:

1. **Push.** For each pending note of this account, call `sync_item` with the payload from [fixtures/payload.json](fixtures/payload.json) and `p_expected_revision = server_revision`. A note is a deletion when `sync_status = pending_delete` or `deleted_at` is set. Apply the response as below. A timeout or network error stops the push and leaves the remaining notes queued. Any other error skips just that note. Retrying is safe because `sync_item` is idempotent.
2. **Pull.** Repeatedly fetch up to 200 rows with `user_id = me AND sync_cursor > checkpoint`, ordered by `sync_cursor`, until a page comes back empty. Apply each page as below.
3. If anything is still pending, report "pending" and retry with backoff. Otherwise record `last_synced_at` and report "synced".

### Applying an upload response ([fixtures/upload.json](fixtures/upload.json))

- **saved**: if the local row still equals what was sent, replace it with the server row (`synced`, new revision). If it was edited during the upload but still has the same `server_revision`, keep the edit pending and only update `server_revision`. If the row is gone or its revision moved, do nothing.
- **conflict** or **missing**: only if the local row still equals exactly what was sent (compare every column, in one transaction):
  - Replace the local row with the server row, or delete it when the outcome is `missing`.
  - Save a **conflict copy** of the local version, unless the local version was a delete and the server row is also deleted or missing. The copy gets a new UUID, `created_at = now`, title `Conflict copy — <title>` (or `Delete conflict — <title>` for a delete; just the label when the trimmed title is empty), both menu bar flags off, `deleted_at`, `archived_at` and `server_revision` null, and `pending_insert`. Then run another sync pass so the copy is uploaded.
- Any other response, or a row with a different id or account, is a format error.

### Applying a pulled page ([fixtures/download.json](fixtures/download.json))

Reject the whole page (format error, nothing applied) if any cursor does not increase, any row belongs to another account, or any row has no revision. Otherwise, in one transaction, and only if the page's last cursor is above the stored checkpoint:

- No local row: insert the server row as `synced`, unless it is a tombstone.
- Local row of this account, `synced`, with `server_revision` null or lower than the server's: replace it with the server row. A tombstone replaces it too and hides the note.
- Anything else (pending edits, same or older revision, a guest row): leave it. A pending note keeps its old `server_revision`, so its next upload gets a conflict if the server moved on.
- Save the page's last cursor as the checkpoint.

## When to sync

- On launch, when the app returns to the foreground, when connectivity comes back, and every 5 minutes.
- 350 ms after the last local edit (debounced).
- A request that arrives during a pass is queued and runs right after it.
- Retry backoff after a failure: 2, 4, 8, 16, 32, then 60 s. Reset after a successful pass.
- Offline: report "offline" and schedule a retry.

## Account safety

Every pass remembers which account it started for. If the account changes or sign-out starts, the pass stops writing. Sign-out offers to keep or remove this account's local notes. Removing is refused if more notes became pending than the user approved. Removing also clears widget and menu bar data, the checkpoint and `last_synced_at`.

## Backup format

Export and import use JSON `{"format":"clue-notes","version":1,"exported_at":…,"notes":[{title, content, icon, pinned, show_in_menu_bar, show_archived_in_menu_bar, created_at, archived_at, icon_color?}]}`. `icon_color` is written only when it isn't grey; a missing or unknown value imports as grey. Import creates new UUIDs, sets `updated_at = now`, and marks notes `pending_insert` when signed in (`synced` in guest mode). It inserts and never overwrites. The Flutter version was `lib/core/database/note_backup.dart` (tag `flutter-final`).
