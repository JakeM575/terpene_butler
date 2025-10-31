// android/build.gradle.kts  (root / project level)

// Central repos for all modules
allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Optional: keep your custom build dir relocation
val newBuildDir: Directory =
    rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    layout.buildDirectory.value(newSubprojectBuildDir)
}

// Standard clean
tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}