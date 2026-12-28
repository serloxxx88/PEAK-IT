plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.peakit"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    androidResources {
        noCompress += listOf("mp4", "m4a")
    }

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.peakit"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        // Dart requires a patch number. The public beta label omits a zero patch.
        versionName = flutter.versionName.replace(Regex("""^(\d+\.\d+)\.0-beta$"""), "$1-beta")
    }

    // Only the local QA command opts in. Keep the public APK name and CI unchanged.
    val qa = providers.environmentVariable("PEAKIT_LOCAL_QA").orNull == "true"
    defaultConfig.buildConfigField("boolean", "LOCAL_QA", qa.toString())
    if (qa) {
        flavorDimensions += "distribution"
        productFlavors.create("qa") {
            dimension = "distribution"
            versionName = "сборка QA-WIP"
        }
    }
    val betaKeystore = if (qa) null else providers.environmentVariable("PEAKIT_ANDROID_KEYSTORE").orNull
    val betaSigning = betaKeystore?.let { path ->
        signingConfigs.create("beta") {
            storeFile = file(path)
            storePassword = providers.environmentVariable("ANDROID_KEYSTORE_PASSWORD").get()
            keyAlias = providers.environmentVariable("ANDROID_KEY_ALIAS").get()
            keyPassword = providers.environmentVariable("ANDROID_KEY_PASSWORD").get()
        }
    }

    if (providers.environmentVariable("PEAKIT_COMPRESS_NATIVE_LIBRARIES").orNull == "true") {
        packaging {
            jniLibs.useLegacyPackaging = true
        }
    }

    val localSigning = signingConfigs.getByName("debug")
    buildTypes.configureEach {
        if (name == "release" && !qa) {
            manifestPlaceholders["peakLabel"] = "PEAK-IT"
            signingConfig = betaSigning ?: localSigning
        } else {
            manifestPlaceholders["peakLabel"] = "PEAK-IT QA"
            applicationIdSuffix = ".debug"
            signingConfig = localSigning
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
