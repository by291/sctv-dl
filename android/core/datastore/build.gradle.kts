plugins {
    alias(libs.plugins.sctv.android.library)
    alias(libs.plugins.sctv.android.hilt)
}

android {
    namespace = "com.sctv.dl.core.datastore"
}

dependencies {
    api(projects.core.model)

    implementation(libs.androidx.datastore.preferences)
    implementation(libs.kotlinx.coroutines.core)

    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.turbine)
}
