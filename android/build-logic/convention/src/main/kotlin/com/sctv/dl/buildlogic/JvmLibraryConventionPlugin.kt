package com.sctv.dl.buildlogic

import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.api.plugins.JavaPluginExtension
import org.gradle.api.tasks.compile.JavaCompile
import org.gradle.kotlin.dsl.configure
import org.gradle.kotlin.dsl.withType
import org.jetbrains.kotlin.gradle.dsl.KotlinJvmProjectExtension

/**
 * Convention plugin for pure-JVM Kotlin modules (such as `:core:model`).
 *
 * Compiles directly on the pinned Gradle Daemon JVM while targeting Java 17 bytecode
 * (avoiding a separate JDK 17 download) and enables JUnit 5 so domain logic, URL allowlists,
 * filename sanitization, and Quick Jump ranking run fast without Android framework stubs.
 */
class JvmLibraryConventionPlugin : Plugin<Project> {

    override fun apply(target: Project) {
        with(target) {
            pluginManager.apply("org.jetbrains.kotlin.jvm")

            extensions.configure<JavaPluginExtension> {
                sourceCompatibility = SCTV_JAVA_VERSION
                targetCompatibility = SCTV_JAVA_VERSION
            }

            tasks.withType<JavaCompile>().configureEach {
                options.release.set(SCTV_JAVA_RELEASE)
            }

            extensions.configure<KotlinJvmProjectExtension> {
                compilerOptions {
                    jvmTarget.set(SCTV_JVM_TARGET)
                }
            }

            configureJUnit5()
        }
    }
}
