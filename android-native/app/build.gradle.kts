plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.kotlin.compose)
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
        versionCode = 18
        versionName = "0.8.0"
    }

    buildTypes {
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
    implementation(libs.credentials)
    implementation(libs.credentials.play)
    implementation(libs.googleid)
    implementation(libs.biometric)
    implementation(libs.fragment)
}
