# macOS release verification

Release uses Hardened Runtime and `Runner/Release.entitlements`. The DMG configuration uses the existing local storage location. Enabling App Sandbox requires migrating existing local notes and preferences into the app container first.

The release entitlements permit outbound requests and the loopback listener used by Google OAuth. The browser flow uses Supabase's token exchange. Configure `http://127.0.0.1:46489/auth/callback` as an allowed redirect URL in Supabase.

Local builds currently use an ad hoc identity from `Runner/Configs/Release.xcconfig`. To distribute a DMG, archive with your Developer ID Application certificate in Xcode, submit the signed app for notarization, and staple the accepted ticket before packaging. Follow Apple's [distribution guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).

Inspect the resulting app before distribution.

```sh
codesign --verify --deep --strict --verbose=2 /path/to/Clue.app
codesign --display --verbose=4 /path/to/Clue.app
codesign --display --entitlements :- /path/to/Clue.app
xcrun stapler validate /path/to/Clue.app
spctl --assess --type execute --verbose=2 /path/to/Clue.app
```

Confirm the signature reports your Developer ID authority and the runtime flag. Check the release entitlements and test Google sign-in, Apple sign-in, App Lock, menu bar copy, launch at login, and reading notes saved by the previous installation. Run these checks against the signed release on a Mac before distributing the DMG.
