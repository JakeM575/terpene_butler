// android/build.gradle.kts — project-level

buildscript {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
    dependencies {
        classpath("com.android.tools.build:gradle:8.6.0")
        classpath("com.google.gms:google-services:4.4.2")
        classpath(kotlin("gradle-plugin", version = "2.1.0"))
        // Crashlytics plugin so app module can apply id("com.google.firebase.crashlytics")
        classpath("com.google.firebase:firebase-crashlytics-gradle:3.0.2")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Keep build output outside module dirs
val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// ---- AGP 8 namespace shims for older plugins ----
// No imports needed; use fully-qualified class name.
subprojects {
    // 1) flutter_native_timezone_updated_gradle
    if (name == "flutter_native_timezone_updated_gradle") {
        plugins.withId("com.android.library") {
            extensions.configure(com.android.build.gradle.LibraryExtension::class.java) {
                @Suppress("UnstableApiUsage")
                this.namespace = "dev.fluttercommunity.flutter_native_timezone_updated_gradle"
            }
        }
    }
    // 2) image_gallery_saver
    if (name == "image_gallery_saver") {
        plugins.withId("com.android.library") {
            extensions.configure(com.android.build.gradle.LibraryExtension::class.java) {
                @Suppress("UnstableApiUsage")
                // Any unique, Java-style namespace is fine
                this.namespace = "com.terpenebutler.vendor.image_gallery_saver"
            }
        }
    }
}

/**
 * --- Global Java/Kotlin alignment for all Android library subprojects ---
 * Fixes: Inconsistent JVM-target compatibility (Java 1.8 vs Kotlin 21)
 * We pin both Java and Kotlin to 17 for every Android library plugin module.
 */
subprojects {
    // Force Java 17 for Android library modules
    plugins.withId("com.android.library") {
        extensions.configure(com.android.build.gradle.LibraryExtension::class.java) {
            @Suppress("UnstableApiUsage")
            compileOptions {
                sourceCompatibility = JavaVersion.VERSION_17
                targetCompatibility = JavaVersion.VERSION_17
                // harmless if unused by a module
                isCoreLibraryDesugaringEnabled = true
            }
        }
    }
    // Force Kotlin JVM target 17 for Android modules using Kotlin
    plugins.withId("org.jetbrains.kotlin.android") {
        extensions.configure(org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension::class.java) {
            compilerOptions {
                jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            }
        }
    }
}
