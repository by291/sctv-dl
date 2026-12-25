plugins {
    alias(libs.plugins.sctv.android.library)
    alias(libs.plugins.sctv.android.hilt)
}

android {
    namespace = "com.sctv.dl.core.data"
}

dependencies {
    api(projects.core.model)
    implementation(projects.core.network)
    implementation(projects.core.database)
    implementation(projects.core.datastore)

    implementation(libs.kotlinx.coroutines.core)

    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.turbine)
}
