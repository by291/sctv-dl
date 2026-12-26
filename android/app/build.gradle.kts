plugins {
    alias(libs.plugins.sctv.android.application)
    alias(libs.plugins.sctv.android.compose)
    alias(libs.plugins.sctv.android.hilt)
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "com.sctv.dl"
}

// Hilt 2.61 (latest release as of Kotlin 2.5.0) transitively pulls kotlin-metadata-jvm 2.3.21,
// which only reads metadata up to 2.4.0. Align the metadata reader with the project Kotlin version
// until Hilt ships an upgraded transitive dependency.
configurations.configureEach {
    resolutionStrategy.eachDependency {
        if (requested.group == "org.jetbrains.kotlin" && requested.name == "kotlin-metadata-jvm") {
            useVersion(libs.versions.kotlin.get())
            because("Hilt 2.61 must parse Kotlin 2.5.0 metadata during root component compilation")
        }
    }
}

dependencies {
    implementation(projects.core.model)
    implementation(projects.core.network)
    implementation(projects.core.database)
    implementation(projects.core.datastore)
    implementation(projects.core.data)
    implementation(projects.core.download)
    implementation(projects.core.player)
    implementation(projects.core.designsystem)

    implementation(projects.feature.home)
    implementation(projects.feature.bookmarks)
    implementation(projects.feature.watch)
    implementation(projects.feature.search)
    implementation(projects.feature.downloads)
    implementation(projects.feature.history)
    implementation(projects.feature.settings)

    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.core.splashscreen)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.navigation3)

    implementation(libs.androidx.compose.material3.adaptive.navigation.suite)
    implementation(libs.androidx.compose.material3.adaptive.navigation3)
    implementation(libs.androidx.compose.material.icons.extended)
    implementation(libs.androidx.navigation3.runtime)
    implementation(libs.androidx.navigation3.ui)

    implementation(libs.androidx.work.runtime.ktx)
    implementation(libs.androidx.hilt.work)
    ksp(libs.androidx.hilt.compiler)

    implementation(libs.okhttp)
    implementation(libs.coil.compose)
    implementation(libs.coil.network.okhttp)

    implementation(libs.kotlinx.serialization.core)
    implementation(libs.kotlinx.serialization.json)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.turbine)
}
