plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

/// Reads a secret from the environment first, then from Gradle properties.
/// CI injects the keystore via env vars; a developer can put them in
/// ~/.gradle/gradle.properties. Neither ever lands in the repo.
fun secretValue(name: String): String? {
    val envValue = providers.environmentVariable(name).orNull?.trim()
    if (!envValue.isNullOrEmpty()) {
        return envValue
    }
    return (findProperty(name) as String?)?.trim()?.takeIf { it.isNotEmpty() }
}

val releaseKeystoreFile = secretValue("ANDROID_UPLOAD_KEYSTORE_PATH")
    ?.let { file(it) }
    ?.takeIf { it.exists() }
val releaseKeyAlias = secretValue("ANDROID_UPLOAD_KEY_ALIAS")
val releaseKeystorePassword = secretValue("ANDROID_UPLOAD_KEYSTORE_PASSWORD")
val releaseKeyPassword = secretValue("ANDROID_UPLOAD_KEY_PASSWORD")
val hasReleaseSigning = releaseKeystoreFile != null &&
    !releaseKeyAlias.isNullOrEmpty() &&
    !releaseKeystorePassword.isNullOrEmpty() &&
    !releaseKeyPassword.isNullOrEmpty()

android {
    namespace = "com.jarz.courier"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
        // flutter_local_notifications / foreground-task style plugins pull in
        // java.time APIs that need desugaring below API 26.
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // Its OWN application id and OWN Firebase app. Never reuse the POS app's
        // id or its App Distribution tester list — a courier build pushed to POS
        // staff (or vice versa) is a support incident, not an inconvenience.
        applicationId = "com.jarz.courier"

        // 24 (Android 7.0). Below that the foreground-service and notification
        // channel behaviour diverges enough to need a second code path, and the
        // fleet's handsets are all newer.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Mirrors the POS app so the same CI release scripts work: staging builds
    // install alongside production ones.
    flavorDimensions += "environment"

    productFlavors {
        create("staging") {
            dimension = "environment"
            applicationIdSuffix = ".staging"
            versionNameSuffix = "-staging"
            manifestPlaceholders["appLabel"] = "Jarz Courier Staging"
        }

        create("production") {
            dimension = "environment"
            manifestPlaceholders["appLabel"] = "Jarz Courier"
        }
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseKeystoreFile
                storePassword = releaseKeystorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                // Local release builds still work with debug signing.
                signingConfigs.getByName("debug")
            }
        }
    }
}

// google-services is applied ONLY when the config file is present.
//
// Without this guard the whole build fails with "File google-services.json is
// missing" before the Firebase project exists — which would block every local
// build and every CI run for a feature (push) that the app treats as optional.
if (file("google-services.json").exists() ||
    file("src/staging/google-services.json").exists() ||
    file("src/production/google-services.json").exists()
) {
    apply(plugin = "com.google.gms.google-services")
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
