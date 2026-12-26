plugins {
    alias(libs.plugins.sctv.android.library)
    alias(libs.plugins.sctv.android.hilt)
    alias(libs.plugins.sctv.android.room)
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "com.sctv.dl.core.data"
}

dependencies {
    api(projects.core.model)
    api(libs.okhttp)
    api(libs.okhttp.coroutines)

    implementation(libs.kotlinx.coroutines.core)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.androidx.datastore.preferences)

    testImplementation(libs.okhttp.mockwebserver)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.turbine)
}
