plugins {
    alias(libs.plugins.sctv.android.feature)
}

android {
    namespace = "com.sctv.dl.feature.bookmarks"
}

dependencies {
    implementation(libs.androidx.compose.material.icons.extended)
    implementation(libs.androidx.hilt.lifecycle.viewmodel.compose)
}
