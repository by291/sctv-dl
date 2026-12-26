package com.sctv.dl.buildlogic

import org.gradle.api.JavaVersion
import org.gradle.api.Project
import org.gradle.api.artifacts.VersionCatalog
import org.gradle.api.artifacts.VersionCatalogsExtension
import org.gradle.api.tasks.testing.Test
import org.gradle.kotlin.dsl.dependencies
import org.gradle.kotlin.dsl.getByType
import org.gradle.kotlin.dsl.withType
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

internal const val SCTV_COMPILE_SDK = 37
internal const val SCTV_COMPILE_SDK_MINOR = 1
internal const val SCTV_TARGET_SDK = 37
internal const val SCTV_MIN_SDK = 31
internal const val SCTV_JAVA_RELEASE = 17
internal val SCTV_JAVA_VERSION = JavaVersion.VERSION_17
internal val SCTV_JVM_TARGET = JvmTarget.JVM_17
internal const val SCTV_APPLICATION_ID = "com.sctv.dl"
internal const val SCTV_VERSION_CODE = 1
internal const val SCTV_VERSION_NAME = "1.0.0"

/**
 * Exposes the centralized root `libs` version catalog to convention plugins so every
 * dependency coordinate and version stays locked to `android/gradle/libs.versions.toml`.
 */
internal val Project.libs: VersionCatalog
    get() = extensions.getByType<VersionCatalogsExtension>().named("libs")

/**
 * Configures JUnit 5 Platform execution and adds the launcher runtime required by Gradle 9.
 */
internal fun Project.configureJUnit5() {
    dependencies {
        "testImplementation"(libs.findLibrary("junit-jupiter").get())
        "testRuntimeOnly"(libs.findLibrary("junit-platform-launcher").get())
    }

    tasks.withType<Test>().configureEach {
        useJUnitPlatform()
    }
}
