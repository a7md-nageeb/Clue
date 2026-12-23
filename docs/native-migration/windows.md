# Native Windows app plan

**Status:** W0–W2 core landed on the Mac; W3–W5 wait for a Windows PC · **Date:** 2026-12-13

A native Windows app for Clue, built to the same rules as the Apple and Android apps: same design, same database, same sync protocol, same Supabase backend. It replaces the Flutter `windows/` target, which never shipped.

## Decisions (2026-12-13)

- **Stack:** WinUI 3 (Windows App SDK) and C# on .NET 10. It gives the real Windows look (Mica, Acrylic, Fluent controls), starts fast, and reaches Windows Hello, the tray and the Store without bridges. The cost is a third copy of the core logic, kept honest by the shared fixtures in [fixtures/](fixtures/).
- **No Flutter import.** The Flutter Windows build never reached users, so there is no `db.sqlite`, session or preferences to carry over. First launch is a fresh install: sign in, or continue as a guest with the starter notes.
- **Same design.** Every screen matches the Mac app (layout, spacing, colours, Nunito / Rubik, Amicons, radii, shadows, animations). The glass becomes Mica behind the window and Acrylic for sheets, menus and the tray flyout. Arabic (دليل, right to left) ships from day one.
- **Build machine:** the user's Windows PC builds and runs the app. `Clue.Core` and its tests are plain .NET, so they also build and run on the Mac with the .NET SDK.

## Repo layout

New folder `windows-native/`, one solution `Clue.sln`:

| Project | Kind | Holds | Mirrors |
|---|---|---|---|
| `Clue.Core` | `net10.0` class library, no Windows APIs | database (Microsoft.Data.Sqlite), `Item`, queries, `ItemStore`, sync rules, sync engine, wire format, backups, fuzzy search, icon search / tags / renames, starter notes, chip order, file clues | `android-native/core`, `apple/ClueKit/Sources/ClueKit` |
| `Clue.Supabase` | `net10.0` class library | auth (browser sign-in, refresh, sign-out) and the sync backend over `HttpClient`: `rpc/sync_item`, paged `items` select, `user_settings` | `SupabaseSyncBackend.kt`, `apple/ClueKit/Sources/ClueSupabase` |
| `Clue.App` | WinUI 3, packaged (MSIX) | windows, screens, tray, hotkey, Windows Hello, settings | `apple/Clue` + `apple/ClueMac` |
| `Clue.Core.Tests` | xUnit | the 28 sync fixtures, backup and search cases, Android core tests ported | `android-native/core/src/test` |

Supabase is called with plain `HttpClient` rather than the community C# SDK: the app needs only GoTrue (PKCE, refresh) and four PostgREST calls, and the wire format is already pinned by fixtures.

`generate_icon_tags.py` gains a third output, `windows-native/Clue.Core/IconTags.cs`, so icon tags stay in step on all three platforms. The Amicons SVGs and the fonts are copied from the shared assets by a build step, not duplicated by hand.

## Mac feature → Windows equivalent

| Mac app | Windows app |
|---|---|
| Main window, SwiftUI screens | Main window with Mica backdrop and custom title bar (`ExtendsContentIntoTitleBar`) |
| Home: chips, search, cards, pin, copy | Same; Ctrl+F focuses search, Ctrl+N new clue |
| Note screen, icon picker, archive, backup, developer tools, Menu page | Same screens. Menu's other apps section reads "Clue on your phone" with iPhone and Android buttons |
| Swipe to delete with undo | Right-click menu and Delete key, same undo toast |
| Menu bar list (search, Top, Recent, icon groups, Quit) | Tray icon (H.NotifyIcon.WinUI) opening an Acrylic flyout with the same sections; click copies |
| Menu bar only (hide from Dock) | Tray only: closing the window keeps Clue in the tray and off the taskbar |
| Start at startup (`SMAppService`) | MSIX `StartupTask`, read back from the system so the toggle is truthful |
| Quick paste, ⌃⌥C | Global hotkey through `RegisterHotKey`, picker window, paste with `SendInput` Ctrl+V, then restore the clipboard. No permission prompt is needed on Windows |
| Touch ID app lock | Windows Hello (`UserConsentVerifier`); the tray flyout hides notes while locked |
| Browser sign-in, loopback `127.0.0.1:46489` | Same flow and port, so no new Supabase redirect URL. Google and Apple |
| Keychain session | Windows Credential Locker (`PasswordVault`) |
| Light / dark / system theme, toast position, text size | Same settings in `ApplicationData.LocalSettings` |
| Sounds, animations, animated logo | Composition animations, same timings ([fluid-transitions.md](fluid-transitions.md)) |
| Tip jar (StoreKit) | Microsoft Store add-ons (`Windows.Services.Store`) if the app ships through the Store; hidden otherwise |
| Single instance | `AppInstance.FindOrRegisterForKey`; a second launch shows the first window |

Left out of v1: Windows 11 Widgets board, Share target, and Lists (waits until Lists ships on the other platforms, per [../lists/PRD.md](../lists/PRD.md)).

## Phases

### W0: Setup

- [ ] On the Windows PC: Visual Studio 2026 with the WinUI workload, .NET 10 SDK, Windows App SDK. Developer Mode on for sideloading MSIX.
- [x] Scaffold `windows-native/` with the four projects and a blank packaged WinUI window.
- [x] CI: a `windows-latest` job in `.github/workflows/native-sync-tests.yml` that runs `dotnet test` and builds `Clue.App`.

### W1: Core (can run on the Mac)

- [x] Database with the same columns and indexes as the other native apps (timestamps in milliseconds), checkpoint table, `user_settings` cache. File clues (`file`, `file_uploads`) match the current Apple and Android cores.
- [x] List, archive, menu, guest, backup and search queries, with change notifications for live UI.
- [x] Sync rules: all 28 fixtures pass. Sync engine: debounce 350 ms, queued passes, 2…60 s backoff, account and pause guards, 5-minute timer, reconnect trigger ([sync-protocol.md](sync-protocol.md)).
- [x] Backup `clue-notes` v1 import and export, tested with `fixtures/backup-v1.json`.
- [x] Fuzzy search and icon search pass `icon-search-cases.json`.

### W2: Supabase and sign-in

- [x] Browser sign-in with PKCE on the loopback port, refresh, sign-out with keep / remove local notes.
- [x] Session in Credential Locker. (`CredentialLockerSessionStore` in `Clue.App`; Mac tests use an in-memory store.)
- [ ] Integration tests against a local Supabase (same setup as `Tests/ClueSupabaseTests`), and a two-device check against an iPhone or Mac on the same account. The tests are written and skip themselves until `CLUE_SUPABASE_URL` and `CLUE_SUPABASE_KEY` are set.

### W3: Main window at parity

Each screen checked side by side against the Mac app: auth, home, note, icon picker, archive, settings, Menu page, backup, developer tools, toasts, theme, English and Arabic.

### W4: Desktop integration

Tray icon and flyout, tray-only mode, start at startup, quick paste hotkey, Windows Hello lock, single instance, keyboard navigation and Narrator labels.

### W5: Release

- [ ] Package identity (for example `ForgottenThings.Clue`), icons for every scale, Store listing in English and Arabic.
- [ ] Ship through the Microsoft Store (free signing, updates, no SmartScreen warning). Optionally a signed MSIX on the website later.
- [ ] Put the real Windows link into `AppLinks` on iOS, Mac and Android (see menu placeholder links).
- [ ] Delete the Flutter `windows/` folder.

## Risks

1. **Three copies of sync.** A rule fixed in Swift and Kotlin but not in C# loses or duplicates notes. Every sync change must update the fixtures first, and CI runs them on all three.
2. **Design drift.** Acrylic and Mica don't look like Liquid Glass. Match the tint, radius, shadow and blur strength rather than the exact material, and review screenshots side by side.
3. **Hotkey clashes.** Ctrl+Alt is AltGr on many European keyboards, so Ctrl+Alt+C can type a character there. The shortcut needs to be changeable, with a default that doesn't clash.
4. **No Mac-side checks.** Screens can only be judged on the Windows PC, so each W3 and W4 step ends with the user's review there.

## Open questions

- **Minimum Windows version:** Windows 11 only (Mica everywhere, no fallback, like the Apple apps' iOS 26 / macOS 26 rule), or also Windows 10 22H2 with an Acrylic or solid fallback?
- **Distribution:** Microsoft Store only, or also a direct download?
- **Quick paste default shortcut:** Ctrl+Shift+Space, Alt+Shift+C, or something else?
- **Tip jar on Windows:** Store add-ons, or leave it out?
