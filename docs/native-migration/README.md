# Native migration plan

Move Clue from Flutter to native apps: **SwiftUI** for iOS and macOS, **Kotlin + Jetpack Compose** for Android. The Supabase backend stays as it is.

## Why native

- The app is small: about 13k lines of Dart, one `items` table and a sync checkpoint table.
- Most of what sets it apart is already native: the iOS widget and share extension, the macOS menu bar and window, the Android widgets. Flutter only feeds them snapshots over MethodChannels.
- The glass UI is imitated with `BackdropFilter`. SwiftUI gets Apple's real Liquid Glass.
- React Native's macOS support is its weakest part, and widgets, the share extension and the menu bar would still need native code behind a bridge.

React Native/Expo becomes the better choice only if web turns into a first-class target, or a single codebase matters more than native feel.

## Decisions (2026-12-02)

- **Goals:** native look and feel, and better performance. **Keep the current design for now:** port the existing screens, layout, colours and glass style faithfully, using native components where they can match it. A redesign comes later, as its own project.
- **Web:** dropped. No web client after the cut-over. The `web/` target and `lib/core/database/connection/web.dart` go away with Flutter.
- **Android:** after Apple. Flutter keeps serving Android until the Compose app reaches parity.
- **Minimum OS:** iOS 26 and macOS 26, so Liquid Glass is always available and no fallback UI is needed. Android min SDK 26 (Android 8).

## Phases

### Phase 0: Lock down the contract (in progress; Flutter keeps shipping)

- [x] Sync protocol spec: [sync-protocol.md](sync-protocol.md)
- [x] Shared fixtures in [fixtures/](fixtures/), checked against the Flutter code by `test/sync_fixtures_test.dart`
- [x] Inventory of on-device state to migrate: [local-state.md](local-state.md)
- [x] Settle the decisions above
- [ ] Check the items marked "verify" in local-state.md on real devices

### Phase 1: Apple core (`ClueKit` Swift package)

Models, SQLite through GRDB, `supabase-swift`, the sync engine, auth (Sign in with Apple, Google), search. On first launch, import the old Drift database and preferences ([local-state.md](local-state.md)). Done when the package passes every fixture.

### Phase 2: iOS app at feature parity

Matching the current design: home, create/edit sheet, detail, archive, swipe-to-delete with undo, settings, Face ID lock, backup import/export (`clue-notes` v1 format), share extension, widget reading straight from `ClueKit`.

### Phase 3: macOS

The same SwiftUI views plus `MenuBarExtra`, launch at login, menu-bar-only mode, window appearance.

### Phase 4: Android

Compose, Room, `supabase-kt`, Credential Manager for Google sign-in, biometrics, share intent, widgets (Glance, or keep the existing RemoteViews widgets). Done when it passes every fixture.

### Phase 5: Release as an update

- Keep the identifiers: iOS `com.forgottenthings.forgottenThings`, macOS `com.forgottenthings.flutterMacos`, Android `com.forgottenthings.forgotten_things`, App Group `group.com.forgottenthings.forgottenThings`. Keep signing Android with the existing upload key.
- Test the data import on devices that have guest notes, unsynced edits and pending deletes.
- Staged rollout: iOS and macOS first while Flutter still ships Android. Retire Flutter once the Compose app reaches parity.

## Repo layout

Build in new `apple/` and `android-native/` folders on a long-running branch while Flutter ships from `main`. When the Apple apps ship, stop building `ios/` and `macos/` from Flutter but keep `lib/` and `android/` until the Compose app replaces them. Keep `supabase/` and these docs.

## Main risks

1. Losing guest or unsynced notes, which exist only on the device. The import in Phase 1 must be tested with those states.
2. Making everyone sign in again if the stored Supabase session can't be carried over.
3. Scope creep from redesigning while porting. Aim for parity first.
