# Deploying versioned note sync

## Production deployment on 22 November 2026

The dashboard deployment added both menu-bar columns and applied the versioned-write and download-cursor schemas from `20261122150000_version_item_writes.sql` and `20261122160000_add_item_sync_cursor.sql`. Insert, retry, revision, conflict, deletion, and owner validation passed in a rolled-back transaction before deployment. Verification after commit found 64 rows, including 35 undeleted notes, with revisions and cursors populated.

Migration-history reconciliation is required before a future CLI `db push`, because these schema changes were applied through the SQL editor. The access-policy cleanup migration and the historical deleted-content cleanup migration still need their own deployment.

Run `supabase start` and `supabase test db` against a fresh local database. In staging, install the matching Clue build on two devices, sync the same note to both, then edit it on both devices while offline. Reconnect them in each order and check for the saved note and the labeled conflict copy. Repeat with a deletion on one device and an edit on the other.

Coordinate the production migration `20261122150000_version_item_writes.sql` with the app update. The migration revokes direct note writes, so older builds can still read notes but their changes stay queued locally until the device updates. Ask users to update the existing installation so it can migrate the SQLite database and upload any queued edits. If an older queued edit has no known server revision and differs from the cloud note, Clue preserves that edit as a conflict copy.

Apply `20261122160000_add_item_sync_cursor.sql` before releasing the app build that downloads by cursor. The migration assigns a cursor to every existing row. In staging, start with a library of more than 1,000 rows that includes deleted notes. Interrupt the first download, reopen Clue, and verify that the download resumes and that a later edit or deletion arrives without a full reload.

Apply `20261122170000_redact_deleted_items.sql` with the guest import and deletion update. It clears the contents of notes already marked deleted while leaving the deletion markers available to offline devices. Verify that deletion removes a note from a second device and that Undo restores the original text even after the server acknowledged the deletion.
