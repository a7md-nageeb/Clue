# Flutter cleanup

The native apps (`apple/`, `android-native/`) have replaced the Flutter app. This plan covers two things: taking the Flutter app out of the repository root, and removing what the native apps still carry from it. Audited 2026-12-14 on `native-migration-phase-0`.

## Part 1: archiving the Flutter app

**Done 2026-12-14.** The Flutter app is at the annotated tag `flutter-final` (commit 195ed96) and removed from the tree. The Android signing files moved to `android-native/signing/` (gitignored except `key.properties.example`) and `android-native/app/build.gradle.kts` reads them there; `:app:validateReleaseSigning` passes. CI, README, `.gitignore` and the migration docs are updated. Left alone on purpose: `dmg/` (the DMG background; move it if the native DMG doesn't use it), `build/` (holds the native release folders and old Flutter DMGs/IPAs; delete the Flutter parts by hand when you no longer want them) and `.idea/`. The tag is local until pushed (`git push origin flutter-final`).

The audit that led to this:

### What is Flutter-only

| Path | Tracked | Notes |
|---|---|---|
| `lib/`, `test/` | yes | The Flutter app and its tests. |
| `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `.metadata` | yes | |
| `forgotten_things.iml`, `.idea/`, `.dart_tool/`, `.flutter-plugins-dependencies` | no | IDE and tool state. Delete. |
| `android/` | yes | **Holds the release keystore** `clue-upload.jks` and `key.properties` (both untracked). The native Android build reads them from here. See below. |
| `ios/`, `macos/`, `linux/`, `web/`, `windows/` | yes | Flutter runners. `macos/Runner/Clue.icon` has uncommitted changes and an untracked `new-clue.icon/`. Check these aren't wanted before archiving. |
| `scripts/build_macos_dmg.sh` | yes | Runs `flutter build macos` and reads `pubspec.yaml`. |
| `scripts/crop_icon.dart`, `scripts/resize_icon.dart` | yes | Dart scripts. |
| `dmg/` | yes | DMG background. Only `build_macos_dmg.sh` uses it. Keep it (move to `apple/dmg/`) if the native DMG uses the same background. |
| `build/` | no | 20 GB. Flutter build output plus the native release folders `build/native-<version>/` (APK, DMG, IPA, archives, 3.5 GB each). |
| `.github/workflows/build-linux.yml` | yes | Builds the Flutter Linux app. Remove. |
| `.github/workflows/native-sync-tests.yml` | yes | The `flutter-fixtures` job and the `lib/**`, `test/**` path filters are Flutter. Keep the `cluekit` job. |
| `README.md` | yes | Still the Flutter template text. Rewrite for the native apps. |
| `.gitignore` | yes | Flutter, Dart and `/android/` sections can go. |

**Stays:** `assets/` (the icon SVGs that `android-native/tools/svg2vd.py` and the Windows plan read, plus sounds and logos), `supabase/`, `docs/`, `apple/`, `android-native/`.

### What native code still points into those paths

- `android-native/app/build.gradle.kts:9-31`: release signing reads `../android/key.properties` and resolves the keystore from `android/`. **This is the only build-breaking link.** Before `android/` moves, move `key.properties` and `clue-upload.jks` to `android-native/signing/` (gitignored) and point `flutterAndroidDir` there. Same key, so updates still install.
- No Xcode project file, Gradle setting, `generate_icon_tags.py` or `svg2vd.py` path points into the Flutter folders.
- Comments only (no build effect): `apple/Config/Info.plist:5`, `apple/Config/ClueMac-Info.plist:5`, `apple/ClueMac/*.swift` naming `macos/Runner/…`, and `apple/Clue/Assets.xcassets/LaunchImage.imageset/README.md` (Flutter template text).
- Docs: `docs/native-migration/README.md:17,26,77`, `sync-protocol.md:3,83` and `local-state.md:39,43` cite `lib/` and `test/` files as the reference. After archiving, say "the Flutter app (tag `flutter-final`)" instead.

### Approach: tag, then delete (recommended)

1. Move the signing files out of `android/` and update `build.gradle.kts` (one small native change).
2. Tag the last commit that has the Flutter app: `git tag flutter-final 195ed96`. Anyone can get it back with `git checkout flutter-final` or `git worktree add ../clue-flutter flutter-final`.
3. `git rm -r` the tracked Flutter paths, delete the untracked tool state, and delete Flutter output in `build/` (keep `build/native-*`).
4. Update CI, README, `.gitignore` and the docs as above.

Why not an `archive/flutter/` folder: the Flutter tree would still be searched, indexed and built by IDEs, and would keep `android/` and `ios/` (about 1.1 GB with their untracked build state) on disk. Git already keeps the history; a tag makes it easy to find. An archive folder is the better choice only if you still want to open or build the Flutter app regularly.

## Part 2: Flutter leftovers in the native apps

### Phase A: comments and docs (safe, no behaviour change)

**Done 2026-12-14.** Every Dart-file and Flutter-runner reference is gone from both apps. Comments that explain kept compatibility (Phase C code, and why ids and class names must not change) stay. The `LaunchImage.imageset/README.md` template file was deleted.

Rewrite header comments that cite Dart files or "like Flutter" so they describe the native code on its own, or drop them. Keep a comment only where it explains a value that must not change (see Phase C).

- **Dart file references** (`// lib/…/foo.dart`, `(foo.dart)` in MARK lines):
  - Apple: `Clue/AppConfig.swift`, `Clue/Views.swift`, `Clue/Home/HomeView.swift`, `Clue/Settings/SettingsScreen.swift`, `Clue/Settings/BackupScreen.swift`, `Clue/Design/Theme.swift`, `Clue/Design/Components.swift`, `Clue/Auth/AuthScreen.swift`, `Clue/Items/ArchiveScreen.swift`, `Clue/Items/ItemOverlays.swift`, `Clue/Items/NoteScreen.swift`, `Clue/Widget/WidgetBridge.swift`, `ClueMac/MenuBarController.swift`, `ClueKit/Sources/ClueKit/NoteBackup.swift`, `ClueKit/Sources/ClueSupabase/BrowserSignIn.swift`.
  - Android (`app/src/main/kotlin/com/forgottenthings/forgotten_things/`): `Gates.kt`, `MainActivity.kt`, `WidgetBridge.kt`, `AppConfig.kt`, `home/HomeScreen.kt`, `items/ArchiveScreen.kt`, `items/IconPicker.kt`, `items/ItemMenus.kt`, `items/NoteActions.kt`, `items/NoteScreen.kt`, `items/SwipeToDelete.kt`, `items/TextSizeSheet.kt`, `auth/AuthScreen.kt`, `settings/SettingsScreen.kt`, `ui/Buttons.kt`, `ui/Icons.kt`, `ui/Theme.kt`, `ui/Toast.kt`; plus `core/.../NoteBackup.kt`.
- **"Like Flutter" / "Flutter's X" wording**: `Clue/ClueApp.swift:23` (MainFlutterWindow), `Clue/AppModel.swift:33`, `Clue/Design/Theme.swift:12-132`, `Clue/Design/Components.swift:46-243` ("Flutter finish", "Flutter gloss"), `Clue/Auth/AuthScreen.swift:197,234`, `ClueMac/MacApp.swift:1,98,117`, `ClueMac/MenuBarItemRowView.swift:1`, `ClueKit/Sources/ClueKit/ItemStore.swift:25`, `ClueKit/Sources/ClueSupabase/GoogleSignInFlow.swift:17`; Android `Navigation.kt:8,25`, `ui/Overlays.kt:1`, `ui/Effects.kt` (BoxShadow, Color.lerp, BoxDecoration notes), `ui/Theme.kt:61,94`, `ui/Buttons.kt:18,29`, `items/SwipeToDelete.kt:57`, `ClueAuth.kt:61`, `AppConfig.kt:16`, `AuthScreen.kt:3`, `core/.../ItemStore.kt:20`.
  - In `ui/Effects.kt` the blur formula comment (sigma = blur × 0.57735 + 0.5) explains the numbers; reword it rather than delete it.
- **Plist and asset comments**: `apple/Config/Info.plist:5`, `apple/Config/ClueMac-Info.plist:5`, `apple/Clue/Assets.xcassets/LaunchImage.imageset/README.md` (delete the file; check `LaunchImage` is still used first).
- **Tests and test comments**: `ClueKit/Tests/ClueKitTests/SyncFixtureTests.swift:1-2` and `android-native/core/src/test/.../Fixtures.kt:14` mention `test/sync_fixtures_test.dart`.
- **Docs**: `docs/native-migration/README.md`, `sync-protocol.md` and `local-state.md` treat `lib/` as the reference. Make the fixtures and these docs the reference.

### Phase B: dead code

**Done 2026-12-14.** `clearLegacyPendingCopy()` and `pendingCopyKey` are removed. The four aliases that mattered (`hotel` → `bed`, `parking` → `car`, `lock` → `lock-locked`, `seat` → `ticket`) are in `icon-renames.json` and the generated `IconRenames`; the alias lists are gone from all three files. The other three aliases never applied, because those icons exist. The widget's category picker now resolves saved names through the snapshot's renames. Checked: iOS and Mac build, Android app compiles, and the Android icon, color and backup tests pass.

- `apple/ClueWidget/WidgetData.swift:63` `clearLegacyPendingCopy()` and `pendingCopyKey`: defined, never called. Remove.
- Icon aliases (`hotel → bed`, `note → sticky-note`, …) in `apple/Clue/Design/Components.swift:8`, `apple/ClueWidget/WidgetData.swift:160` and `android-native/.../ui/Icons.kt:18`: they map names the Flutter app stored to the current pack. Notes in Supabase may still hold those names, so either keep them and fold them into `icon-renames.json` (one rename table on all platforms), or run a one-off server migration that rewrites the old names and then delete the aliases. Folding into `icon-renames.json` is the safe option.
- `.github/workflows/native-sync-tests.yml` `flutter-fixtures` job (goes with Part 1).

### Phase C: data and sync compatibility (needs a decision)

These exist so a device that updates from the Flutter app keeps its notes, settings and sign-in. Removing them strands any user who skips the native update for a while and updates later. Decide a cut-off (for example 6 months after the last Flutter build left the stores), then remove together on all platforms.

| Item | Files | What it does | When it can go |
|---|---|---|---|
| Flutter database import | `apple/ClueKit/Sources/ClueKit/Legacy/LegacyDatabaseImport.swift`, `android-native/core/.../LegacyImport.kt` (`LegacyDatabaseImport`), callers in `apple/Clue/AppModel.swift:115-190` and `android-native/.../ClueApp.kt:88,170-208`, tests `LegacyImportTests` on both, fixture `docs/native-migration/fixtures/legacy-drift-v9.sqlite` | Copies Drift's `db.sqlite` (schema 9) into the native database on first launch, renames it `.imported`. Guest users with unsynced notes depend on this. | After the cut-off. Synced users lose nothing; guest users who never ran a native build would lose local notes. |
| Flutter preferences and session | `apple/ClueKit/Sources/ClueKit/Legacy/LegacyPreferences.swift`, `LegacyPreferences` in `LegacyImport.kt`, `AppModel.adopt` (`AppModel.swift:551`), `AppSettings.adopt` (`AppSettings.kt:61`), `ClueMac/MacApp.swift:9-24` (`flutter.menuBarOnlyPrefsKey`), `restoreLegacySession` in `ClueKit/Sources/ClueSupabase/ClueAuth.swift:61` and `android-native/.../ClueAuth.kt:47`, `SupabaseIntegrationTests.legacySessionCarriesOver` | Reads `flutter.`-prefixed settings (`UserDefaults` / `FlutterSharedPreferences`) and the supabase_flutter refresh token so users stay signed in. | Same cut-off. Without it, late updaters must sign in again and lose settings. |
| Schema kept identical to Drift v9 | `apple/ClueKit/Sources/ClueKit/ClueDatabase.swift:42`, `android-native/core/.../ClueDatabase.kt:26` | Lets the import be a straight copy; timestamps stay Unix seconds. | Can change freely after the import is removed. No need to change it just for cleanliness. |
| Rows without `icon_color` | `SyncRules.swift:7`, `SyncRules.kt:7`, `WireFormat.swift:12`, `WireFormat.kt:33`, fixture `payload.json` (commit 195ed96) | Keeps the local color when a server row has no `icon_color`, because Flutter clients save without the key. | Once no Flutter client can write, the server always returns the column. Keep the rule until then; it is cheap. |
| `icon_colors_uploaded.<user>` one-off upload | `ClueKit/Sources/ClueKit/ItemStore.swift:160`, `android-native/core/.../ItemStore.kt:125` | Uploads colors set before the server had the column. | Not Flutter-specific, but it is a one-off migration; remove when everyone has run it. |
| Backup format v1 explicit nulls | `NoteBackup.swift:119`, `NoteBackup.kt:27`, `NoteBackupTests` on both | Writes `icon` and `archived_at` as nulls so Flutter can read native backups. | The native readers don't need the nulls. Keep reading Flutter backups (users may have old files); writing nulls can stop whenever. Low priority. |
| Widget snapshot format | `apple/Clue/Widget/WidgetBridge.swift:8`, `android-native/.../WidgetBridge.kt` | "Unchanged from the Flutter app." Both ends are native now. | Free to change; nothing to do unless the format needs to change. |

### Phase D: identifiers that affect store builds (keep)

Changing any of these makes the store treat Clue as a different app, or breaks placed widgets and shared data. Recommendation: **keep them and only update comments**.

- Android `applicationId` and `namespace` `com.forgottenthings.forgotten_things` (`android-native/app/build.gradle.kts:40,46`). The Kotlin package and folder `com/forgottenthings/forgotten_things/` could move to `com.forgottenthings.clue` while `applicationId` stays, but **not** `ForgottenThingsWidgetProvider` (or any other receiver placed widgets name; see `AndroidManifest.xml:63`): its fully qualified class name is part of the widget's component name. A package move is possible if those classes keep their old package; weigh it against a large diff in files with uncommitted work.
- Android release keystore `clue-upload.jks` (the Flutter upload key). Must stay the same key.
- Apple bundle ids `com.forgottenthings.forgottenThings` (+ `.ClueWidget`, `.ShareExtension`, `.AutoFill`) and the Mac app `com.forgottenthings.flutterMacos` (`apple/Clue.xcodeproj/project.pbxproj:528-813`). The Mac id says "flutter" but changing it means a new App Store listing and loses the Mac's local data path (`AppModel.swift:115`).
- App Group `group.com.forgottenthings.forgottenThings` (`apple/Config/*.entitlements`, `AppConfig.swift:8`, `ClueShare/ShareViewController.swift:8`, `ClueAutoFill/AutoFillModel.swift:20`, `ClueWidget/WidgetData.swift:43`). Changing it loses widget and extension data.
- Logger subsystem `com.forgottenthings.forgottenThings` (`AppModel.swift:14`): harmless; may change to `com.clue.app` or similar at any time.
- OAuth callback scheme and Google client ids (`AndroidManifest.xml:25`, `AppConfig.kt:16`, `GoogleSignInFlow.swift:17`): shared with Supabase config; keep.

## Suggested order

1. Part 1 (archive), with the signing move.
2. Phase A and Phase B in one pass; quick compile of both apps.
3. Decide the Phase C cut-off date; remove in one change per platform pair when it passes.
4. Phase D: comments only, unless you decide on the Kotlin package move.
