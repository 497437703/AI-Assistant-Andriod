allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

fun Project.applyMissingAndroidNamespace() {
    val androidExt = extensions.findByName("android") ?: return
    if (androidExt !is com.android.build.gradle.BaseExtension) return
    if (!androidExt.namespace.isNullOrEmpty()) return
    val manifest = file("src/main/AndroidManifest.xml")
    val pkg =
        if (manifest.exists()) {
            Regex("""package="([^"]+)"""")
                .find(manifest.readText())
                ?.groupValues
                ?.get(1)
        } else {
            null
        }
    androidExt.namespace = pkg ?: "com.lhht.${name.replace("-", "_")}"
}

// AGP 8 requires namespace. flutter_pcm_player 0.0.1 still only has
// package= in its manifest. This does not change native packaging.
subprojects {
    pluginManager.withPlugin("com.android.library") {
        applyMissingAndroidNamespace()
    }
    pluginManager.withPlugin("com.android.application") {
        applyMissingAndroidNamespace()
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
