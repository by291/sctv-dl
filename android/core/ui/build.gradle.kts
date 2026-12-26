plugins {
    alias(libs.plugins.sctv.android.library)
    alias(libs.plugins.sctv.android.compose)
}

android {
    namespace = "com.sctv.dl.core.ui"
}

dependencies {
    api(projects.core.model)

    implementation(libs.androidx.compose.foundation)
    implementation(libs.androidx.compose.material.icons.extended)
    implementation(libs.coil.compose)
}
