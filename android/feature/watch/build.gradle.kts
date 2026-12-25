plugins {
    alias(libs.plugins.sctv.android.feature)
}

android {
    namespace = "com.sctv.dl.feature.watch"
}

dependencies {
    implementation(projects.core.download)
    implementation(projects.core.player)

    implementation(libs.androidx.compose.material.icons.extended)
    implementation(libs.androidx.compose.material3.adaptive)
    implementation(libs.androidx.compose.material3.adaptive.layout)
    implementation(libs.androidx.hilt.lifecycle.viewmodel.compose)
}
