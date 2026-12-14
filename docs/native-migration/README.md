# Native migration plan

Move Clue from Flutter to native apps: **SwiftUI** for iOS and macOS, **Kotlin + Jetpack Compose** for Android. The Supabase backend stays as it is.

## Why native

- The app is small: about 13k lines of Dart, one `items` table and a sync checkpoint table.
- Most of what sets it apart is already native: the iOS widget and share extension, the macOS menu bar and window, the Android widgets. Flutter only feeds them snapshots over MethodChannels.
- The glass UI is imitated with `BackdropFilter`. SwiftUI gets Apple's real Liquid Glass.
- React Native's macOS support is its weakest part, and widgets, the share extension and the menu bar would still need native code behind a bridge.

React Native/Expo becomes the better choice only if web turns into a first-class target, or a single codebase matters more than native feel.

## Decisions (2026-12-02)

- **Goals:** native look and feel, and better performance. **Same exact design everywhere:** every screen, sheet, menu, toast and widget must match the Flutter app (layout, spacing, colours, fonts, icons, corner radii, shadows, glass effects, animations). Each screen is checked side by side against a screenshot of the Flutter app. Native components are used only where they render identically. A redesign, if any, comes later as its own project.
- **Web:** dropped. No web client after the cut-over. The `web/` target and `lib/core/database/connection/web.dart` go away with Flutter.
- **Android:** after Apple. Flutter keeps serving Android until the Compose app reaches parity.
- **Minimum OS:** iOS 26 and macOS 26, so Liquid Glass is always available and no fallback UI is needed. Android min SDK 26 (Android 8).

## Phases

### Phase 0: Lock down the contract (in progress; Flutter keeps shipping)

- [x] Sync protocol spec: [sync-protocol.md](sync-protocol.md)
- [x] Shared fixtures in [fixtures/](fixtures/), checked against the Flutter code by `test/sync_fixtures_test.dart` (now only at the tag `flutter-final`)
- [x] Inventory of on-device state to migrate: [local-state.md](local-state.md)
- [x] Settle the decisions above
- [ ] Check the items marked "verify" in local-state.md on real devices

### Phase 1: Apple core (`ClueKit` Swift package, in progress)

[`apple/ClueKit`](../../apple/ClueKit) has two targets. `ClueKit` holds the database (GRDB), the queries, the sync rules, the sync engine and the legacy import; it has no network code. `ClueSupabase` adapts supabase-swift as the sync backend and handles sign-in. Run the tests with `swift test` in `apple/ClueKit`.

- [x] Notes database with the same columns and indexes as Flutter schema 9 (timestamps in milliseconds)
- [x] List, archive, menu bar, guest, backup and search queries, with live observation
- [x] Sync rules: all 28 shared fixtures pass
- [x] Sync engine: debounce, queued passes, retry backoff, account and pause guards; tested with two simulated devices against an in-memory copy of `sync_item`
- [x] Supabase backend and auth: Apple and Google ID-token sign-in, sign-out, restoring the Flutter session from its refresh token
- [x] Import of the Flutter database (tested with a file written by the real Drift schema, `fixtures/legacy-drift-v9.sqlite`, and with an older schema 4 file) and of the Flutter preferences
- [x] Backup export/import (`clue-notes` v1), tested with a backup exported by the Flutter app (`fixtures/backup-v1.json`)
- [x] CI: `.github/workflows/native-sync-tests.yml` runs `swift test` and the Flutter fixture test
- [ ] Run the Supabase integration suite (`Tests/ClueSupabaseTests`) against a local Supabase. It's written and skips itself until `CLUE_SUPABASE_URL` and `CLUE_SUPABASE_KEY` are set:
  ```bash
  brew install --cask orbstack && brew install supabase/tap/supabase
  supabase start          # from the repository root
  supabase status -o env  # copy API_URL and the publishable key
  cd apple/ClueKit && CLUE_SUPABASE_URL=http://127.0.0.1:54321 CLUE_SUPABASE_KEY=<key> swift test --filter SupabaseIntegration
  ```

### Phase 2: iOS app at feature parity

**Started:** `apple/Clue.xcodeproj` is the native iOS app (bundle ID `com.forgottenthings.forgottenThings`, App Group, version 0.8.0 build 18, iOS 26). It opens the notes database in the App Group, imports the Flutter data on first launch, signs in with Apple, syncs, and shows a plain notes list with search, add and delete. The import was checked in the simulator: a planted Flutter database and settings came across, and the old file was renamed. The screens below replace that placeholder UI.

Every screen matches the Flutter app exactly: home, create/edit sheet, detail, archive, swipe-to-delete with undo, settings, Face ID lock, backup import/export (`clue-notes` v1 format), share extension, widget reading straight from `ClueKit`.

### Phase 3: macOS

The same SwiftUI views plus `MenuBarExtra`, launch at login, menu-bar-only mode, window appearance.

### Phase 4: Android

Compose, Room, `supabase-kt`, Credential Manager for Google sign-in, biometrics, share intent, widgets (Glance, or keep the existing RemoteViews widgets). Done when it passes every fixture.

### Phase 5: Release as an update

- Keep the identifiers: iOS `com.forgottenthings.forgottenThings`, macOS `com.forgottenthings.flutterMacos`, Android `com.forgottenthings.forgotten_things`, App Group `group.com.forgottenthings.forgottenThings`. Keep signing Android with the existing upload key.
- Test the data import on devices that have guest notes, unsynced edits and pending deletes.
- Staged rollout: iOS and macOS first while Flutter still ships Android. Retire Flutter once the Compose app reaches parity.

### Phase 6: Windows

WinUI 3 and C#, decided 2026-12-13. Plan: [windows.md](windows.md).

## Repo layout

Build in new `apple/` and `android-native/` folders on a long-running branch while Flutter ships from `main`. When the Apple apps ship, stop building `ios/` and `macos/` from Flutter but keep `lib/` and `android/` until the Compose app replaces them. Keep `supabase/` and these docs.

Done 2026-12-14: the Flutter app is removed from the tree and kept at the git tag `flutter-final`. Leftovers in the native apps: [flutter-cleanup.md](flutter-cleanup.md).

## Main risks

1. Losing guest or unsynced notes, which exist only on the device. The import in Phase 1 must be tested with those states.
2. Making everyone sign in again if the stored Supabase session can't be carried over.
3. Scope creep from redesigning while porting. Aim for parity first.
