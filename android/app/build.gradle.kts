plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
}

android {
    namespace = "com.telaviva.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        // Direct distribution remains compatible with the Android 11 TV baseline.
        disable += "ExpiredTargetSdkVersion"
    }

    defaultConfig {
        // The mobile and TV clients have distinct install identities.
        applicationId = "com.telaviva.app"
        minSdk = 21
        targetSdk = 30
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += "device"
    productFlavors {
        create("mobile") {
            dimension = "device"
            applicationId = "com.telaviva.app"
        }
        create("television") {
            dimension = "device"
            applicationId = "com.telaviva.tv"
        }
    }

    val releaseStoreFile = System.getenv("ANDROID_KEYSTORE_PATH")
    val releaseStorePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
    val releaseKeyAlias = System.getenv("ANDROID_KEY_ALIAS")
    val releaseKeyPassword = System.getenv("ANDROID_KEY_PASSWORD")
    val hasPermanentReleaseKey = !releaseStoreFile.isNullOrBlank() &&
        !releaseStorePassword.isNullOrBlank() &&
        !releaseKeyAlias.isNullOrBlank() &&
        !releaseKeyPassword.isNullOrBlank()

    signingConfigs {
        if (hasPermanentReleaseKey) {
            create("permanentRelease") {
                storeFile = file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    if (System.getenv("REQUIRE_PERMANENT_ANDROID_SIGNING") == "true" && !hasPermanentReleaseKey) {
        error("Permanent Android release signing is required, but the keystore configuration is incomplete.")
    }

    buildTypes {
        release {
            signingConfig = if (hasPermanentReleaseKey) {
                signingConfigs.getByName("permanentRelease")
            } else {
                // CI artifacts remain sideloadable; production updates require a permanent keystore.
                signingConfigs.getByName("debug")
            }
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
