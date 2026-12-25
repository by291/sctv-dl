package com.sctv.dl.buildlogic

import com.android.build.api.dsl.LibraryExtension
import org.gradle.api.JavaVersion
import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.kotlin.dsl.configure
import org.jetbrains.kotlin.gradle.dsl.KotlinBaseExtension

/**
 * Convention plugin for Android library modules using AGP 9 built-in Kotlin.
 *
 * Deliberately avoids applying `org.jetbrains.kotlin.android` (forbidden under AGP 9).
 * Standardizes SDK levels (`minSdk = 31`, `compileSdk = 37`), Java 17 compilation,
 * and JUnit 5 host unit test execution.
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
                    sourceCompatibility = JavaVersion.VERSION_17
                    targetCompatibility = JavaVersion.VERSION_17
                }

                testOptions {
                    unitTests.all { test ->
                        test.useJUnitPlatform()
                    }
                }
            }

            // AGP 9 registers the `kotlin` extension automatically for Android modules.
            extensions.configure<KotlinBaseExtension> {
                jvmToolchain(SCTV_JAVA_TOOLCHAIN)
            }

            configureJUnit5()
        }
    }
}
