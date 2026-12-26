package com.sctv.dl.buildlogic

import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.kotlin.dsl.dependencies

/**
 * Convention plugin wiring Dagger Hilt dependency injection with KSP code generation.
 *
 * Note: AndroidX integrations such as `hilt-work` and `androidx.hilt:hilt-compiler` are
 * added only by modules that use them (e.g. `:core:download` and `:app`).
 */
class AndroidHiltConventionPlugin : Plugin<Project> {

    override fun apply(target: Project) {
        with(target) {
            pluginManager.apply("com.google.devtools.ksp")
            pluginManager.apply("com.google.dagger.hilt.android")

            // Hilt 2.61 transitively pulls an older `kotlin-metadata-jvm` that cannot read
            // Kotlin 2.5.0 metadata. Align the metadata reader across every Hilt module.
            val kotlinVersion = libs.findVersion("kotlin").get().requiredVersion
            configurations.configureEach {
                resolutionStrategy.eachDependency {
                    if (requested.group == "org.jetbrains.kotlin" && requested.name == "kotlin-metadata-jvm") {
                        useVersion(kotlinVersion)
                        because("Hilt must parse Kotlin $kotlinVersion metadata during component compilation")
                    }
                }
            }

            dependencies {
                "implementation"(libs.findLibrary("hilt-android").get())
                "ksp"(libs.findLibrary("hilt-compiler").get())
            }
        }
    }
}
