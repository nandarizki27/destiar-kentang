allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

// Injeksi namespace dan paksa compileSdk 34 untuk library bawaan yang usang
subprojects {
    plugins.withId("com.android.library") {
        val android = project.extensions.findByName("android")
        if (android is com.android.build.gradle.BaseExtension) {
            // Naikkan compileSdk ke 34 agar kompatibel dengan AndroidX terbaru
            android.compileSdkVersion(34)

            // Injeksi namespace jika belum diset oleh plugin
            if (android.namespace == null) {
                if (project.name == "blue_thermal_printer") {
                    android.namespace = "id.kakzaki.blue_thermal_printer"
                } else {
                    android.namespace = "com.pos.${project.name.replace('-', '_')}"
                }
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}