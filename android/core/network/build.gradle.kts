plugins {
    alias(libs.plugins.sctv.android.library)
    alias(libs.plugins.sctv.android.hilt)
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "com.sctv.dl.core.network"
}

dependencies {
    api(projects.core.model)

    implementation(libs.okhttp)
    implementation(libs.ktor.client.core)
    implementation(libs.ktor.client.okhttp)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.core)

    testImplementation(libs.okhttp.mockwebserver)
    testImplementation(libs.ktor.client.mock)
    testImplementation(libs.kotlinx.coroutines.test)
}
