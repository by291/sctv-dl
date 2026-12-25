package com.sctv.dl.buildlogic

import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.kotlin.dsl.dependencies

/**
 * Composite convention plugin for isolated feature modules (`:feature:*`).
 *
 * Combines Android library, Compose, and Hilt conventions and attaches the shared
 * domain/data/design-system baseline plus lifecycle and Navigation 3 runtime APIs.
 * Feature modules must never depend on sibling feature modules.
 */
class AndroidFeatureConventionPlugin : Plugin<Project> {

    override fun apply(target: Project) {
        with(target) {
            pluginManager.apply("sctv.android.library")
            pluginManager.apply("sctv.android.compose")
            pluginManager.apply("sctv.android.hilt")

            dependencies {
                "implementation"(project(":core:model"))
                "implementation"(project(":core:data"))
                "implementation"(project(":core:designsystem"))

                "implementation"(libs.findLibrary("androidx-lifecycle-runtime-compose").get())
                "implementation"(libs.findLibrary("androidx-lifecycle-viewmodel-compose").get())
                "implementation"(libs.findLibrary("androidx-navigation3-runtime").get())

                "testImplementation"(libs.findLibrary("kotlinx-coroutines-test").get())
                "testImplementation"(libs.findLibrary("turbine").get())
            }
        }
    }
}
