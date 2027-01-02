allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// Dhadda scans QR codes only (lib/screens/scan_screen.dart). Without the other
// barcode types and the parts nothing calls, the scanner library is 0.9 MB
// instead of 2.6 MB per phone type. Scanning another type needs its
// ZXING_ENABLE_ switch back on. No build ID: it would differ per computer, and
// F-Droid must be able to build the same file (docs/FDROID.md).
subprojects {
    if (name == "flutter_zxing") {
        plugins.withId("com.android.library") {
            extensions.configure<com.android.build.api.dsl.LibraryExtension>("android") {
                defaultConfig.externalNativeBuild.cmake.arguments(
                    "-DZXING_ENABLE_1D=OFF",
                    "-DZXING_ENABLE_AZTEC=OFF",
                    "-DZXING_ENABLE_DATAMATRIX=OFF",
                    "-DZXING_ENABLE_MAXICODE=OFF",
                    "-DZXING_ENABLE_PDF417=OFF",
                    "-DCMAKE_SHARED_LINKER_FLAGS=-Wl,--exclude-libs,ALL -Wl,--gc-sections -Wl,--build-id=none",
                )
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
