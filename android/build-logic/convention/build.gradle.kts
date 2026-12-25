import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    `kotlin-dsl`
}

group = "com.sctv.dl.buildlogic"

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
    }
}

dependencies {
    compileOnly(libs.android.gradlePlugin)
    compileOnly(libs.kotlin.gradlePlugin)
    compileOnly(libs.compose.gradlePlugin)
    compileOnly(libs.ksp.gradlePlugin)
    compileOnly(libs.hilt.gradlePlugin)
    compileOnly(libs.room.gradlePlugin)
}

tasks {
    validatePlugins {
        enableStricterValidation = true
        failOnWarning = true
    }
}

gradlePlugin {
    plugins {
        register("jvmLibrary") {
            id = libs.plugins.sctv.jvm.library.get().pluginId
            implementationClass = "com.sctv.dl.buildlogic.JvmLibraryConventionPlugin"
        }

        register("androidLibrary") {
            id = libs.plugins.sctv.android.library.get().pluginId
            implementationClass = "com.sctv.dl.buildlogic.AndroidLibraryConventionPlugin"
        }

        register("androidApplication") {
            id = libs.plugins.sctv.android.application.get().pluginId
            implementationClass = "com.sctv.dl.buildlogic.AndroidApplicationConventionPlugin"
        }

        register("androidCompose") {
            id = libs.plugins.sctv.android.compose.get().pluginId
            implementationClass = "com.sctv.dl.buildlogic.AndroidComposeConventionPlugin"
        }

        register("androidHilt") {
            id = libs.plugins.sctv.android.hilt.get().pluginId
            implementationClass = "com.sctv.dl.buildlogic.AndroidHiltConventionPlugin"
        }

        register("androidRoom") {
            id = libs.plugins.sctv.android.room.get().pluginId
            implementationClass = "com.sctv.dl.buildlogic.AndroidRoomConventionPlugin"
        }

        register("androidFeature") {
            id = libs.plugins.sctv.android.feature.get().pluginId
            implementationClass = "com.sctv.dl.buildlogic.AndroidFeatureConventionPlugin"
        }
    }
}
