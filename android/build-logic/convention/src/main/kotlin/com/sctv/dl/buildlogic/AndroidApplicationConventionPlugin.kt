package com.sctv.dl.buildlogic

import com.android.build.api.dsl.ApplicationExtension
import org.gradle.api.JavaVersion
import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.kotlin.dsl.configure
import org.jetbrains.kotlin.gradle.dsl.KotlinBaseExtension

/**
 * Convention plugin for the `:app` Android application entry module.
 *
 * Uses AGP 9 built-in Kotlin (no `org.jetbrains.kotlin.android`) and locks application ID,
 * versioning, Android 12+ (`minSdk = 31`) baseline, SDK 37 target, Java 17 toolchain, and
 * JUnit 5 unit testing.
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
                    sourceCompatibility = JavaVersion.VERSION_17
                    targetCompatibility = JavaVersion.VERSION_17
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
            }

            extensions.configure<KotlinBaseExtension> {
                jvmToolchain(SCTV_JAVA_TOOLCHAIN)
            }

            configureJUnit5()
        }
    }
}
