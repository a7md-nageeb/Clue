# Android release signing

Copy `key.properties.example` to `key.properties` and enter the keystore path, passwords, and alias. A relative keystore path is resolved from this directory. Both the properties file and keystores are ignored by Git.

For an existing Play Console application, use its registered upload key. For an APK distributed directly to users, use the signing key from the previous release so Android can install updates over it. Keep the key and its passwords in your password manager and backup storage.

For a new application, create an upload key with the JDK's interactive command. It prompts for passwords.

```sh
keytool -genkeypair -v -keystore /path/to/clue-upload.jks -alias clue-upload -keyalg RSA -keysize 2048 -validity 10000
```

Check the configuration before building.

```sh
cd android
./gradlew :app:validateReleaseSigningConfiguration :app:validateSigningRelease
```

From the project root, build the Play Store bundle with `flutter build appbundle --release` or a distributable APK with `flutter build apk --release`. Release builds require the configured key.

Inspect an APK's signing certificate with the Android SDK's `apksigner verify --print-certs path/to/app.apk` and compare its SHA-256 fingerprint with the expected release certificate. For a Play bundle, use `keytool -printcert -jarfile path/to/app.aab` and compare it with the upload certificate registered in Play Console.

Register the APK's signing SHA-1 in Google Cloud as an Android OAuth client for package `com.forgottenthings.forgotten_things`, in the same project as the web OAuth client used by Supabase. Keep separate Android OAuth registrations for debug and release certificates. For Google Play distribution, also register the app-signing certificate used by Play. After changing the signing key, test Google sign-in using the actual release APK.
