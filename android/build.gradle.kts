import com.diffplug.spotless.LineEnding
import dev.detekt.gradle.extensions.DetektExtension

// Top-level plugin declarations keep versions centralized and aligned on one root classpath.
// Note: org.jetbrains.kotlin.android is intentionally omitted because AGP 9 provides built-in Kotlin.
plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.android.library) apply false
    alias(libs.plugins.kotlin.jvm) apply false
    alias(libs.plugins.compose.compiler) apply false
    alias(libs.plugins.kotlin.serialization) apply false
    alias(libs.plugins.ksp) apply false
    alias(libs.plugins.hilt) apply false
    alias(libs.plugins.spotless)
    alias(libs.plugins.detekt) apply false
}

// Unified Kotlin & Gradle Kotlin DSL formatting via Spotless + ktlint.
spotless {
    lineEndings = LineEnding.UNIX

    kotlin {
        target("**/*.kt")
        targetExclude("**/build/**", "**/.gradle/**")
        ktlint().editorConfigOverride(
            mapOf(
                "ktlint_code_style" to "android_studio",
                "ktlint_function_naming_ignore_when_annotated_with" to "Composable",
                "ktlint_standard_no-wildcard-imports" to "disabled",
                "max_line_length" to "120"
            )
        )
        trimTrailingWhitespace()
        endWithNewline()
    }

    kotlinGradle {
        target("**/*.kts")
        targetExclude("**/build/**", "**/.gradle/**")
        ktlint().editorConfigOverride(
            mapOf(
                "ktlint_code_style" to "android_studio",
                "max_line_length" to "120"
            )
        )
        trimTrailingWhitespace()
        endWithNewline()
    }
}

// Attach Detekt 2.0 (Kotlin Analysis API) to every code subproject with one shared ruleset.
subprojects {
    val detektPluginId = rootProject.libs.plugins.detekt.get().pluginId
    val detektConfigFile = rootProject.file("config/detekt/detekt.yml")

    fun applyDetektConfig() {
        pluginManager.apply(detektPluginId)

        extensions.configure<DetektExtension> {
            buildUponDefaultConfig.set(true)
            parallel.set(true)
            config.setFrom(detektConfigFile)
            ignoreFailures.set(false)
        }
    }

    pluginManager.withPlugin("com.android.application") { applyDetektConfig() }
    pluginManager.withPlugin("com.android.library") { applyDetektConfig() }
    pluginManager.withPlugin("org.jetbrains.kotlin.jvm") { applyDetektConfig() }
}
