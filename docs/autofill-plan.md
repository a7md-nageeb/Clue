# Clue in AutoFill: plan

Goal: from any text field on iPhone, Mac and Android, the user can pick a clue
and have its text typed into the field, without opening Clue.

## What the user gets

| Platform | Where Clue appears | One-time setup |
|---|---|---|
| iOS 26 | Edit menu on any text field → **AutoFill → Clue** → picker | Settings → General → AutoFill & Passwords → turn on Clue |
| macOS | Not through AutoFill (see below): a global shortcut (⌃⌥C) opens the picker and pastes the clue | Allow Clue in Accessibility once |
| Android | (1) Text-selection menu → **Clue**. (2) Optional: Clue chips in the keyboard bar | (1) none. (2) Settings → Autofill service → Clue (replaces their password manager) |

What gets inserted: the clue's **content**; a clue with no content inserts its
title. The picker shows pinned clues first, then the rest, with the same
fuzzy search as the app. Archived and deleted clues are left out.

Locked or signed out: if app lock is on, the picker asks for Face ID /
Touch ID / device PIN first. If no one is signed in (and not in guest mode),
the picker says "Open Clue to sign in" and inserts nothing.

## Finding from the spike (Dec 2026)

- The SDK marks text insertion (`prepareInterfaceForUserChoosingTextToInsert`,
  `completeRequest(withTextToInsert:)`) as **iOS 18+ only,
  `API_UNAVAILABLE(macos)`**. On the Mac, AutoFill extensions can only offer
  passwords, passkeys and one-time codes, so Clue cannot appear there as
  free text.
- Mac replacement: the Mac app is already not sandboxed and lives in the
  menu bar. A global shortcut opens a small Clue
  picker; choosing a clue pastes it into the frontmost app (copy + simulated
  Cmd-V, then restore the clipboard). Needs the Accessibility permission
  once. The Services menu ("Insert from Clue") is a possible extra.
- iOS spike target `ClueAutoFill` builds, installs, and shows up as a
  provider in Settings → General → AutoFill & Passwords. The simulator's
  AutoFill sheet never opens (not even for Apple Passwords), so the
  insertion itself must be checked on a real iPhone.

## Phase 1: shared data for the extensions (Apple)

The extension is a separate, sandboxed process, so it needs the notes in the
App Group.

- **iOS:** the database is already in the App Group
  (`AppModel.databaseURL`). The extension opens it **read-only** with
  ClueKit (`ClueDatabase`), so the list is always current. It runs no sync.
- **macOS (no longer needed for AutoFill):** the Mac app is not sandboxed and keeps its database in
  Application Support, which a sandboxed extension can't read. Rather than
  moving the database, the Mac app writes a small snapshot,
  `autofill/clues.json`, to the App Group container whenever notes change
  (same pattern as `Clue/Widget/WidgetBridge.swift`). The Mac app gets the App
  Group entitlement for this.
- A privacy flag in the shared defaults (like `widget_notes_private`) tells
  the extension whether notes may be shown and whether to require app lock.
  On sign-out the Mac snapshot is deleted.

## Phase 2: the AutoFill extension (iOS)

One new target, `ClueAutoFill` (iOS only).

- Info.plist: `NSExtensionPointIdentifier = com.apple.authentication-services-credential-provider-ui`,
  and under `ASCredentialProviderExtensionCapabilities`:
  `ProvidesTextToInsert = YES` (nothing else, so Clue never claims to be a
  password manager).
- Entitlements: App Group + `com.apple.developer.authentication-services.autofill-credential-provider`.
- `ASCredentialProviderViewController` subclass:
  - `prepareInterfaceForUserChoosingTextToInsert()` → shows the picker.
  - Picking a clue → `extensionContext.completeRequest(withTextToInsert:)`.
  - Cancel → `cancelRequest(withError: ASExtensionError(.userCanceled))`.
- Picker UI in SwiftUI using the app's Design components (search field, rows
  with icon + color + title), sized for the AutoFill sheet.
- Settings screen in the app: an "AutoFill" row that explains the setup and
  opens the right settings page
  (`ASSettingsHelper.openCredentialProviderAppSettings()`).

## Phase 3: Android, text-selection menu

Small and safe; works next to any password manager.

- New `ProcessTextActivity` with an intent filter for
  `android.intent.action.PROCESS_TEXT` (`text/plain`), label "Clue".
- Opens a Compose bottom sheet with the same picker (search, pinned first),
  reading from the app's database through `core` (`ItemQueries`).
- If the field is editable (`EXTRA_PROCESS_TEXT_READONLY` is false), returns
  the clue as the replacement text; otherwise copies it and shows a toast.
- App lock goes through `Biometrics.kt`.
- Limit: the menu shows up only once some text is selected, so on an empty
  field the user types a character and selects it first.

## Phase 4: Android, AutofillService (optional)

For users willing to make Clue their autofill service.

- `ClueAutofillService : AutofillService`, declared with
  `BIND_AUTOFILL_SERVICE` and an `autofill-service` XML.
- `onFillRequest`: find the focused editable text field in the
  `AssistStructure`, skipping password fields, and return:
  - inline chips (Android 11+, `InlineSuggestionsRequest`) for the top few
    pinned clues, plus a "Search Clue…" chip
  - the same as a dropdown on keyboards without inline support.
- Datasets need authentication when app lock is on: the chip opens the
  picker / biometric prompt and returns the filled dataset.
- `onSaveRequest`: none (Clue doesn't save what the user types).
- Settings screen: an "Autofill" row that warns it replaces their current
  autofill service, then opens `Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE`.

## Risks to check early

1. **Text insertion in other apps (Apple):** verify the AutoFill → Clue menu
   item appears in Safari, Notes, Messages, Mail, and a few third-party apps
   (Slack, WhatsApp, Chrome). Apps with custom text views may not show it.
   This is checked with a bare-bones extension before building the picker.
2. ~~Mac App Group ID~~ (no Mac extension now). Was: a non-sandboxed Mac app with the `group.` prefix
   needs the group registered in the developer account; may need the
   team-ID-prefixed form instead.
3. **Extension memory:** keep the extension light: no Supabase, no sync, read
   only.
4. **Android inline chips** depend on the keyboard; Gboard and Samsung support
   them, others fall back to the dropdown.

## Status (Dec 2026)

- iOS: `apple/ClueAutoFill/` picker done (read-only DB, search, app lock,
  signed-out). Needs a check on a real iPhone; the simulator can't open
  the AutoFill sheet.
- Mac: quick paste done (`apple/ClueMac/QuickPaste*.swift`,
  `GlobalHotKey.swift`): ⌃⌥C (no menu bar entry).
- Android: text-selection "Clue" done
  (`android-native/.../autofill/`). Phase 4 (AutofillService) not started.

## Order of work

1. Spike: an empty iOS text-insertion extension that inserts "hello"; test
   the apps in risk 1. Go / no-go.
2. Phase 1 + 2 on iOS, then the Mac shortcut picker.
3. Phase 3 on Android.
4. Phase 4 if wanted after using 1–3.

Flutter is not touched.
