plugins {
    alias(libs.plugins.sctv.android.feature)
}

android {
    namespace = "com.sctv.dl.feature.home"
}

dependencies {
    implementation(libs.androidx.compose.material.icons.extended)
    implementation(libs.androidx.compose.material3.adaptive)
    implementation(libs.androidx.hilt.lifecycle.viewmodel.compose)
}
