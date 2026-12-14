import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// ---------------------------------------------------------------------------
// White-label: per-client values come from android/client.properties, which
// tool/whitelabel.dart generates from clients/<id>/config.json.
// Do NOT hardcode a client here.
// ---------------------------------------------------------------------------
val client = Properties().apply {
    val f = rootProject.file("client.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
fun clientProp(key: String, fallback: String): String = client.getProperty(key) ?: fallback
val hasReleaseKey = client.getProperty("storeFile")?.let { file(it).exists() } == true

android {
    namespace = "com.example.multitalent_poc"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = clientProp("applicationId", "com.example.multitalent_poc")
        resValue("string", "app_name", clientProp("appName", "Bullion POC").replace("'", "\\'"))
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
    }

    buildFeatures {
        resValues = true
    }

    signingConfigs {
        // Shared demo debug key (ci/demo-debug.keystore) so every build of a
        // client - local or CI - has the same signature and installs over the last one.
        client.getProperty("debugStoreFile")?.let { path ->
            getByName("debug") {
                storeFile = file(path)
                storePassword = "android"
                keyAlias = "androiddebugkey"
                keyPassword = "android"
            }
        }
        if (hasReleaseKey) {
            create("release") {
                storeFile = file(client.getProperty("storeFile"))
                storePassword = client.getProperty("storePassword")
                keyAlias = client.getProperty("keyAlias")
                keyPassword = client.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Each client has its own upload key (Play Store needs one per app).
            // Falls back to debug signing so the POC still runs without keys.
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
