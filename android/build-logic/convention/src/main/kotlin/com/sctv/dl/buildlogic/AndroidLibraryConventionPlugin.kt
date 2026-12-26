package com.sctv.dl.buildlogic

import com.android.build.api.dsl.LibraryExtension
import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.kotlin.dsl.configure
import org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension

/**
 * Convention plugin for Android library modules using AGP 9 built-in Kotlin.
 *
 * Deliberately avoids applying `org.jetbrains.kotlin.android` (forbidden under AGP 9).
 * Standardizes SDK levels (`minSdk = 31`, `compileSdk = 37`), Java 17 bytecode targeting
 * on the unified Gradle Daemon JVM, and JUnit 5 host unit test execution.
 */
class AndroidLibraryConventionPlugin : Plugin<Project> {

    override fun apply(target: Project) {
        with(target) {
            pluginManager.apply("com.android.library")

            extensions.configure<LibraryExtension> {
                compileSdk {
                    version = release(SCTV_COMPILE_SDK) {
                        minorApiLevel = SCTV_COMPILE_SDK_MINOR
                    }
                }

                defaultConfig {
                    minSdk = SCTV_MIN_SDK
                }

                compileOptions {
                    sourceCompatibility = SCTV_JAVA_VERSION
                    targetCompatibility = SCTV_JAVA_VERSION
                }

                testOptions {
                    unitTests.all { test ->
                        test.useJUnitPlatform()
                    }
                }

                lint {
                    lintConfig = rootProject.file("config/lint/lint.xml")
                    abortOnError = true
                    warningsAsErrors = false
                    checkReleaseBuilds = false
                }
            }

            // AGP 9 registers the `kotlin` extension automatically for Android modules;
            // emit Java 17 bytecode using the pinned Daemon JVM rather than requiring a second JDK.
            extensions.configure<KotlinAndroidProjectExtension> {
                compilerOptions {
                    jvmTarget.set(SCTV_JVM_TARGET)
                }
            }

            configureJUnit5()
        }
    }
}
