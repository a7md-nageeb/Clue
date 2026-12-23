# On-device state to carry over

What the Flutter app leaves on a device, and what the native app has to read on its first launch so the update loses nothing. Items marked **verify** should be confirmed on a real install before Phase 1 relies on them.

Paths under `lib/` refer to the Flutter app, which now lives only at the git tag `flutter-final`.

## 1. Notes database (must migrate)

Drift SQLite file `db.sqlite`, schema version 9 (`PRAGMA user_version`).

| Platform | Location |
|---|---|
| iOS | app sandbox `Documents/db.sqlite` (not in the App Group) |
| Android | `/data/data/com.forgottenthings.forgotten_things/app_flutter/db.sqlite` |
| macOS | `getApplicationDocumentsDirectory()`. The Release build is **not sandboxed**, so this is probably `~/Documents/db.sqlite` in the user's own Documents folder (**verify**). Debug builds are sandboxed, under `~/Library/Containers/com.forgottenthings.flutterMacos/Data/Documents/`. |

Encoding (Drift defaults; the project has no `build.yaml`):

- Timestamps are `INTEGER` **Unix seconds**, so sub-second precision is lost.
- Booleans are `INTEGER` 0/1.
- Columns are snake_case, as in [sync-protocol.md](sync-protocol.md). Tables: `items` and `item_sync_checkpoints(user_id, cursor)`.

This file is the only copy of **guest notes** and of **unsynced edits and deletes**. The native import must copy every row as it is, including `sync_status`, `server_revision` and tombstones, and must also copy the checkpoint. It should then rename the old file rather than delete it, so a failed import can be retried.

## 2. Preferences

`shared_preferences` (the legacy API) stores keys with a `flutter.` prefix. On iOS and macOS they live in `NSUserDefaults.standard`. On Android they live in the `FlutterSharedPreferences` XML file, with ints stored as Long.

| Key (without the prefix) | Type | Meaning |
|---|---|---|
| `theme_mode` | int | Index of Flutter `ThemeMode`: 0 system, 1 light, 2 dark |
| `biometrics_enabled` | bool | App lock |
| `note_text_size_index` | int | Note text size step |
| `toast_from_bottom` | bool | Toast position (default true) |
| `guest_mode_enabled` | bool | User chose guest mode |
| `startAtStartupPrefsKey` | bool | macOS launch at login (cached; the system login item is the source of truth) |
| `menuBarOnlyPrefsKey` | bool | macOS menu-bar-only mode |
| `last_synced_at.<userId>` | int | Unix **milliseconds** |
| `sb-<project-ref>-auth-token` | string | Supabase session JSON, including the refresh token |

**Session:** `supabase_flutter` 2.x keeps the session in shared preferences under the key above, not in the Keychain. (`flutter_secure_storage` is a dependency but `lib/` doesn't use it.) The native client can read the stored refresh token and call `setSession` / `refreshSession`, so users stay signed in. If that fails, fall back to asking them to sign in, after the database import so nothing is lost. On first launch, move the token into the Keychain / EncryptedSharedPreferences and delete the plain copy.

## 3. Widget and menu bar data (rebuilt, no migration)

- iOS: App Group `group.com.forgottenthings.forgottenThings`: `snapshot.json`, `copy.png`, `icons/*.png`, written by `lib/core/widgets/widget_snapshot.dart`.
- Android: `filesDir/widget_data/` (same files) plus widget preferences in `WidgetDataStore.kt`.
- macOS: menu bar items are pushed live over the `ace/menubar` channel and not stored.

The native app writes these from its own database, so they don't need to migrate. The existing widget code can read the new data directly.

## 4. Identifiers to keep

| What | Value |
|---|---|
| iOS app | `com.forgottenthings.forgottenThings` |
| iOS widget | `com.forgottenthings.forgottenThings.ClueWidget` |
| macOS app | `com.forgottenthings.flutterMacos` |
| Android app | `com.forgottenthings.forgotten_things` |
| App Group | `group.com.forgottenthings.forgottenThings` |
| Android upload key | `android/clue-upload.jks` (via `key.properties`) |

## Found while taking inventory

- `ios/ShareExtension/ShareViewController.swift` writes to the suite `group.com.forgottenthings`, which differs from the app's App Group. **Verify** whether sharing goes through that path today. In the native app the extension should use the main App Group.
- The Flutter iOS app has no `com.apple.developer.applesignin` entitlement, although its code calls Sign in with Apple. **Verify** that sign-in works in the shipped build. The native app's `apple/Config/Clue.entitlements` includes it.
- Conflict copies were saved with the original note's search columns, so a search for "conflict" missed them. This is fixed in `AppDatabase.applySyncResult`.
