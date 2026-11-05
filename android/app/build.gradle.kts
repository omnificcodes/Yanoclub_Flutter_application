import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Push notifications need the Firebase config file android/app/google-services.json (from the
// Firebase console). Without it the app still builds and runs; push is simply off.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
} else {
    logger.warn("YanoClub: android/app/google-services.json not found; building without push notifications.")
}

// Release signing: android/key.properties (git-ignored) or YANOCLUB_* environment
// variables. When neither is present the release build falls back to the debug
// key so local `flutter build apk --release` keeps working; that build is NOT
// store-ready. See android/key.properties.example.
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
fun signingValue(key: String, env: String): String? = keyProps.getProperty(key) ?: System.getenv(env)
val releaseStoreFile = signingValue("storeFile", "YANOCLUB_KEYSTORE_PATH")
val releaseStorePassword = signingValue("storePassword", "YANOCLUB_KEYSTORE_PASSWORD")
val releaseKeyAlias = signingValue("keyAlias", "YANOCLUB_KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "YANOCLUB_KEY_PASSWORD")
val hasReleaseSigning = listOf(releaseStoreFile, releaseStorePassword, releaseKeyAlias, releaseKeyPassword).all { !it.isNullOrBlank() } && file(releaseStoreFile!!).exists()

android {
    namespace = "com.yanoclub.yanoclub_flutter"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.yanoclub.yanoclub_flutter"
        minSdk = 23
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) signingConfigs.getByName("release") else signingConfigs.getByName("debug")
            if (!hasReleaseSigning) {
                logger.warn("YanoClub: no release keystore configured; signing release with the DEBUG key (not store-ready).")
            }
        }
    }
}

flutter {
    source = "../.."
}
