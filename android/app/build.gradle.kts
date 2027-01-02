import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing comes from android/key.properties (never committed; see
// docs/RELEASE.md). Missing keys fail CLOSED: release builds stop with setup
// instructions instead of silently shipping debug-signed APKs. Explicitly
// unsigned dev releases remain possible with DHADDA_ALLOW_UNSIGNED_RELEASE=1
// (never publish those artifacts). Debug builds and tests are unaffected.
//
// The same opt-in is also accepted as a Gradle property
// (-PdhaddaAllowUnsignedRelease) because F-Droid's build.yml has no field that
// maps to an arbitrary environment variable for the flutter process, so an
// env-only gate would make the tree unbuildable by F-Droid. The property is
// equivalent in force; neither is ever set by a tagged release, so the
// fail-closed default is unchanged.
val keyPropsFile = rootProject.file("key.properties")
val keyProps = Properties()
if (keyPropsFile.exists()) keyProps.load(keyPropsFile.inputStream())
val hasReleaseKeys = keyProps.containsKey("storeFile") &&
    keyProps.containsKey("storePassword") &&
    keyProps.containsKey("keyAlias") &&
    keyProps.containsKey("keyPassword")
val allowUnsignedRelease =
    System.getenv("DHADDA_ALLOW_UNSIGNED_RELEASE") == "1" ||
        (project.findProperty("dhaddaAllowUnsignedRelease")?.toString() == "true")

// Profile builds are the fast .dev test app unless a benchmark asks for its
// own package with -P bench=true (see the profile build type below).
val benchBuild = project.findProperty("bench")?.toString() == "true"

// Whether Dhadda can update itself from GitHub Releases. Google Play forbids
// it and F-Droid updates its own copies, so it is on only for a signed release
// APK; an app bundle (Play) and an unsigned build (F-Droid) leave it out.
// -P dhaddaUpdater=true|false decides otherwise, e.g. to try it in a profile
// build.
val updaterBuild = project.findProperty("dhaddaUpdater")?.toString()?.toBoolean()
    ?: (hasReleaseKeys &&
        gradle.startParameter.taskNames.none { it.contains("bundle", ignoreCase = true) })
val updaterAsked = project.findProperty("dhaddaUpdater")?.toString() == "true"

android {
    namespace = "com.dhadda.expense"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.dhadda.expense"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Release (and all non-debug variants) keep the production label.
        manifestPlaceholders["appLabel"] = "Dhadda"
        // Plugins bring native libraries for every phone type, but a build with
        // --target-platform has Flutter's engine only for the types it names.
        // Without this, such an APK installs on other phones and crashes at
        // start; with it, those phones refuse to install it.
        val abis = mapOf(
            "android-arm" to "armeabi-v7a",
            "android-arm64" to "arm64-v8a",
            "android-x64" to "x86_64",
        )
        val built = project.findProperty("target-platform")?.toString()
            ?.split(",")?.mapNotNull { abis[it] }.orEmpty()
        val splitPerAbi = project.findProperty("split-per-abi")?.toString() == "true"
        if (built.isNotEmpty() && !splitPerAbi) {
            ndk {
                abiFilters.clear()
                abiFilters.addAll(built)
            }
        }
    }

    // No list of libraries encrypted for Google in the APK: nobody else can
    // read it, and F-Droid's scanner rejects it. An app bundle keeps it.
    dependenciesInfo {
        includeInApk = false
    }

    signingConfigs {
        // Populated only when android/key.properties exists; otherwise this
        // config stays empty and is never selected (see buildTypes below).
        create("release") {
            if (hasReleaseKeys) {
                // Paths resolve relative to android/app/.
                storeFile = file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        // Dev-only build: separate package + label so it can never overwrite
        // or be confused with the installed production com.dhadda.expense.
        // No signing, shrinker, applicationId or version changes elsewhere.
        debug {
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appLabel"] = "Dhadda Dev"
        }
        // Profile builds are compiled ahead of time like release, so they start
        // as fast as production. By default they ARE the owner's test app
        // (.dev, "Dhadda Dev", blue icon, debug-signed like the debug build,
        // so the two update each other in place and keep the test data).
        // Benchmarks pass `-P bench=true` (flutter: `--android-project-arg
        // bench=true`) to get their own package, which never touches the .dev
        // or production app or their data.
        maybeCreate("profile").apply {
            if (benchBuild) {
                applicationIdSuffix = ".bench"
                manifestPlaceholders["appLabel"] = "Dhadda Bench"
            } else {
                applicationIdSuffix = ".dev"
                manifestPlaceholders["appLabel"] = "Dhadda Dev"
            }
        }
        release {
            if (hasReleaseKeys) {
                signingConfig = signingConfigs.getByName("release")
            } else if (allowUnsignedRelease) {
                // Explicit F-Droid/development path: genuinely unsigned
                // (no certificate at all — NOT debug-signed). Production
                // GitHub releases never take this branch: without keys and
                // without the flag, the taskGraph guard below fails closed.
                signingConfig = null
                logger.warn(
                    "Building UNSIGNED release (no signing certificate). " +
                        "Never publish this artifact.")
            } else {
                // Placeholder so configuration succeeds for non-release tasks
                // (debug builds, tests). A real release task without keys or
                // the explicit dev flag fails in the taskGraph guard below.
                signingConfig = signingConfigs.getByName("debug")
                logger.warn(
                    "No android/key.properties: release signing not configured.")
            }
        }
    }
}

// The fast .dev test app (profile) shares the debug build's blue launcher icon
// and .dev launcher shortcuts. Release never sees src/debug.
if (!benchBuild) {
    android.sourceSets.getByName("profile").res.srcDir("src/debug/res")
}

// The updater's one permission, REQUEST_INSTALL_PACKAGES (see updaterBuild).
if (updaterBuild) {
    android.sourceSets.getByName("release").manifest.srcFile("src/updater/AndroidManifest.xml")
}
if (updaterAsked) {
    // Replaces src/profile's manifest, whose INTERNET is in src/main too.
    android.sourceSets.getByName("profile").manifest.srcFile("src/updater/AndroidManifest.xml")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// Fail CLOSED at execution time: a real release task without keys and
// without the explicit dev flag stops with setup instructions instead of
// silently shipping a debug-signed "release". Debug builds, tests, and
// DHADDA_ALLOW_UNSIGNED_RELEASE=1 dev builds are unaffected.
gradle.taskGraph.whenReady {
    val wantsRelease = allTasks.any {
        it.name.contains("Release", ignoreCase = true)
    }
    if (wantsRelease && !hasReleaseKeys && !allowUnsignedRelease) {
        throw GradleException(
            "Release signing keys missing: create android/key.properties " +
                "(storeFile/storePassword/keyAlias/keyPassword) per " +
                "docs/RELEASE.md, or set DHADDA_ALLOW_UNSIGNED_RELEASE=1 " +
                "for a clearly-marked dev build that must never be published.")
    }
}

dependencies {
    // Required by flutter_local_notifications (Java 8+ time APIs).
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
