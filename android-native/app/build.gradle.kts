import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.kotlin.compose)
}

// Release builds use the Flutter app's upload key from android/key.properties
// (never committed), so the native app installs over the Flutter one.
// A relative storeFile is resolved from android/, as in the Flutter build.
val flutterAndroidDir = rootProject.file("../android")
val releasePropertiesFile = File(flutterAndroidDir, "key.properties")
val releaseProperties = Properties().apply {
    if (releasePropertiesFile.isFile) releasePropertiesFile.inputStream().use { load(it) }
}
val requiredSigningProperties = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
val missingSigningProperties = requiredSigningProperties.filter { releaseProperties.getProperty(it).isNullOrBlank() }
val releaseKeyStore = releaseProperties.getProperty("storeFile")?.takeIf { it.isNotBlank() }?.let {
    File(it).takeIf(File::isAbsolute) ?: File(flutterAndroidDir, it)
}

val validateReleaseSigning = tasks.register("validateReleaseSigning") {
    group = "verification"
    description = "Checks that the release keystore is configured before building a release."
    doLast {
        check(releasePropertiesFile.isFile && missingSigningProperties.isEmpty()) {
            "Release signing needs android/key.properties with ${requiredSigningProperties.joinToString()}."
        }
        check(releaseKeyStore?.isFile == true) { "The keystore in android/key.properties does not exist." }
    }
}
tasks.configureEach {
    if (name == "preReleaseBuild") dependsOn(validateReleaseSigning)
}

android {
    // Same package and namespace as the Flutter app, so it installs as an
    // update and existing home-screen widgets keep their component names.
    namespace = "com.forgottenthings.forgotten_things"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.forgottenthings.forgotten_things"
        minSdk = 26
        targetSdk = 37
        versionCode = 25
        versionName = "0.8.7"
    }

    signingConfigs {
        create("release") {
            if (missingSigningProperties.isEmpty()) {
                storeFile = releaseKeyStore
                storePassword = releaseProperties.getProperty("storePassword")
                keyAlias = releaseProperties.getProperty("keyAlias")
                keyPassword = releaseProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
        debug {
            // Installs beside the Flutter app, so testing never touches its data.
            applicationIdSuffix = ".nativedebug"
            versionNameSuffix = "-native"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }
}

dependencies {
    implementation(project(":core"))
    implementation(libs.sqlite.bundled)
    implementation(libs.coroutines.android)
    implementation(platform(libs.supabase.bom))
    implementation(libs.supabase.auth)
    implementation(libs.supabase.postgrest)
    implementation(libs.ktor.okhttp)
    implementation(libs.compose.ui)
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.activity.compose)
    implementation(libs.core.ktx)
    implementation(libs.haze)
    implementation(libs.haze.blur)
    implementation(libs.glance.appwidget)
    implementation(libs.credentials)
    implementation(libs.credentials.play)
    implementation(libs.googleid)
    implementation(libs.biometric)
    implementation(libs.fragment)
}
