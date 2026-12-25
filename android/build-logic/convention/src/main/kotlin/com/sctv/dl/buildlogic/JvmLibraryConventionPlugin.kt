package com.sctv.dl.buildlogic

import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.kotlin.dsl.configure
import org.jetbrains.kotlin.gradle.dsl.KotlinJvmProjectExtension

/**
 * Convention plugin for pure-JVM Kotlin modules (such as `:core:model`).
 *
 * Enforces Java 17 bytecode via Kotlin JVM toolchain and enables JUnit 5 so domain logic,
 * URL allowlists, filename sanitization, and Quick Jump ranking run fast without Robolectric
 * or Android framework stubs.
 */
class JvmLibraryConventionPlugin : Plugin<Project> {

    override fun apply(target: Project) {
        with(target) {
            pluginManager.apply("org.jetbrains.kotlin.jvm")

            extensions.configure<KotlinJvmProjectExtension> {
                jvmToolchain(SCTV_JAVA_TOOLCHAIN)
            }

            configureJUnit5()
        }
    }
}
