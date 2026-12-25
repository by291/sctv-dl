plugins {
    alias(libs.plugins.sctv.android.library)
    alias(libs.plugins.sctv.android.hilt)
    alias(libs.plugins.sctv.android.room)
}

android {
    namespace = "com.sctv.dl.core.database"
}

dependencies {
    api(projects.core.model)

    implementation(libs.kotlinx.coroutines.core)

    testImplementation(libs.kotlinx.coroutines.test)
}
