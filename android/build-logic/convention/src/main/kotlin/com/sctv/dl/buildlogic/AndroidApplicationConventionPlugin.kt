package com.sctv.dl.buildlogic

import com.android.build.api.dsl.ApplicationExtension
import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.kotlin.dsl.configure
import org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension

/**
 * Convention plugin for the `:app` Android application entry module.
 *
 * Uses AGP 9 built-in Kotlin (no `org.jetbrains.kotlin.android`) and locks application ID,
 * versioning, Android 12+ (`minSdk = 31`) baseline, SDK 37 target, Java 17 bytecode targeting
 * on the unified Gradle Daemon JVM, and JUnit 5 unit testing.
 */
class AndroidApplicationConventionPlugin : Plugin<Project> {

    override fun apply(target: Project) {
        with(target) {
            pluginManager.apply("com.android.application")

            extensions.configure<ApplicationExtension> {
                compileSdk {
                    version = release(SCTV_COMPILE_SDK) {
                        minorApiLevel = SCTV_COMPILE_SDK_MINOR
                    }
                }

                defaultConfig {
                    applicationId = SCTV_APPLICATION_ID
                    minSdk = SCTV_MIN_SDK
                    targetSdk = SCTV_TARGET_SDK
                    versionCode = SCTV_VERSION_CODE
                    versionName = SCTV_VERSION_NAME
                }

                compileOptions {
                    sourceCompatibility = SCTV_JAVA_VERSION
                    targetCompatibility = SCTV_JAVA_VERSION
                }

                buildTypes {
                    release {
                        isMinifyEnabled = false
                        proguardFiles(
                            getDefaultProguardFile("proguard-android-optimize.txt"),
                            "proguard-rules.pro",
                        )
                    }
                }

                packaging {
                    resources {
                        excludes += "/META-INF/{AL2.0,LGPL2.1}"
                    }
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
                    checkDependencies = true
                    checkReleaseBuilds = false
                }
            }

            // Emit Java 17 bytecode directly on the pinned Daemon JVM rather than requiring a second JDK.
            extensions.configure<KotlinAndroidProjectExtension> {
                compilerOptions {
                    jvmTarget.set(SCTV_JVM_TARGET)
                }
            }

            configureJUnit5()
        }
    }
}
