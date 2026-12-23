# Clue

A micro-reminder app: short notes you can copy in a tap, synced through Supabase.

| Folder | What it is |
|---|---|
| `apple/` | iOS and macOS apps (SwiftUI), widget, share and AutoFill extensions. Shared code in `apple/ClueKit`. Open `apple/Clue.xcodeproj`. |
| `android-native/` | Android app (Kotlin, Jetpack Compose). Open the folder in Android Studio. Release signing reads `android-native/signing/key.properties` (not committed; see `key.properties.example`). |
| `windows-native/` | Windows app (WinUI 3, C#). Shared core in `Clue.Core`; open `Clue.sln` on Windows. Core tests also run on a Mac with the .NET 10 SDK: `dotnet test windows-native/Clue.Core.Tests`. |
| `supabase/` | Database schema, migrations and tests. |
| `assets/` | Shared icon SVGs, sounds and logos the native apps are built from. |
| `docs/native-migration/` | Sync protocol, shared test fixtures, icon tooling and platform plans. |

The original Flutter app is kept in git history at the tag `flutter-final`
(`git worktree add ../clue-flutter flutter-final` to look at it).
