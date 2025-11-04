// android/app/build.gradle.kts

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
}

import java.util.Properties
import java.io.File

// --- Signing (release only) ---
val keystorePropsFile = File(projectDir, "key.properties")
val keystoreProps = Properties().apply {
    if (keystorePropsFile.exists()) {
        keystorePropsFile.inputStream().use { load(it) }
    }
}

android {
    namespace = "com.terpenebutler.app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    // Java 17 + desugaring enabled
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }
    kotlinOptions { jvmTarget = "17" }

    defaultConfig {
        applicationId = "com.terpenebutler.app"
        minSdk = flutter.minSdkVersion // or flutter.minSdkVersion if it's >= 21
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Required when using core library desugaring with transitive libs
        multiDexEnabled = true
    }

    signingConfigs {
        create("release") {
            val storePath = keystoreProps["storeFile"] as String?
                ?: throw GradleException("key.properties missing storeFile")
            val storePass = keystoreProps["storePassword"] as String?
                ?: throw GradleException("key.properties missing storePassword")
            val alias = keystoreProps["keyAlias"] as String?
                ?: throw GradleException("key.properties missing keyAlias")
            val keyPass = keystoreProps["keyPassword"] as String?
                ?: throw GradleException("key.properties missing keyPassword")

            storeFile = file(storePath)
            storePassword = storePass
            keyAlias = alias
            keyPassword = keyPass
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
        debug {
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter { source = "../.." }

dependencies {
    // Desugaring lib (MUST be present because isCoreLibraryDesugaringEnabled = true)
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")

    // Multidex runtime (MUST be present because multiDexEnabled = true)
    implementation("androidx.multidex:multidex:2.0.1")
}
