// Notes database, sync rules and engine, Flutter import and backups.
// Plain Kotlin, so its tests run on the JVM. See docs/native-migration.
plugins {
    alias(libs.plugins.kotlin.jvm)
}

kotlin {
    jvmToolchain(17)
}

dependencies {
    api(libs.coroutines.core)
    api(libs.serialization.json)
    api(libs.sqlite)
    testImplementation(libs.sqlite.bundled)
    testImplementation(libs.kotlin.test)
    testImplementation(libs.coroutines.test)
}

tasks.test {
    // The shared fixtures live in the repository's docs folder.
    systemProperty("clue.fixtures", rootProject.file("../docs/native-migration/fixtures").absolutePath)
}
