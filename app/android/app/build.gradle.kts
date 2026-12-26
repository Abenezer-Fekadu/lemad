plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The key that every version is signed with. Android only installs an update that has the same one.
val key: String? = System.getenv("LEMAD_KEYSTORE")

android {
    namespace = "app.lemad"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.lemad"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (key != null) create("release") {
            storeFile = file(key)
            storePassword = System.getenv("LEMAD_KEYSTORE_PASSWORD")
            keyAlias = System.getenv("LEMAD_KEY_ALIAS") ?: "lemad"
            keyPassword = System.getenv("LEMAD_KEYSTORE_PASSWORD")
            // Some phones have an installer of their own that calls a package invalid without the oldest of these.
            enableV1Signing = true
            enableV2Signing = true
            enableV3Signing = true
        }
    }

    // Half the download, which matters on a slow connection.
    packaging {
        jniLibs.useLegacyPackaging = true
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (key != null) "release" else "debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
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

dependencies {
    implementation("androidx.work:work-runtime:2.10.5")
    implementation("androidx.core:core:1.17.0")
}
