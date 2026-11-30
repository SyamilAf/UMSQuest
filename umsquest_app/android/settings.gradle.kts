pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.13.0" apply false
    // START: FlutterFire Configuration
    id("com.google.gms.google-services") version("4.3.15") apply false
    // END: FlutterFire Configuration
    id("org.jetbrains.kotlin.android") version "2.2.20" apply false
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.PREFER_SETTINGS)
    repositories {
        google()
        mavenCentral()

        // Flutter's own precompiled engine binaries. Normally added
        // automatically by Flutter's tooling, but PREFER_SETTINGS above
        // means only repositories listed HERE get used, so it must be
        // declared explicitly or the build can't find io.flutter:* artifacts.
        maven {
            url = uri("https://storage.googleapis.com/download.flutter.io")
        }

        // Shorebird's custom Flutter engine binaries (used by
        // `shorebird release` / `shorebird patch`). Normal `flutter run`
        // builds find their files in the repo above and never reach this one.
        maven {
            url = uri("https://download.shorebird.dev/download.flutter.io")
        }

        // Mapbox Maven repository (needed to download mapbox_maps_flutter's
        // native SDK during the build)
        maven {
            url = uri("https://api.mapbox.com/downloads/v2/releases/maven")
            authentication {
                create<BasicAuthentication>("basic")
            }
            credentials {
                username = "mapbox"
                password = providers.gradleProperty("MAPBOX_DOWNLOADS_TOKEN").getOrElse("")
            }
        }
    }
}

include(":app")
