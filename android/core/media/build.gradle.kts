plugins {
    alias(libs.plugins.sctv.android.library)
    alias(libs.plugins.sctv.android.compose)
    alias(libs.plugins.sctv.android.hilt)
}

android {
    namespace = "com.sctv.dl.core.media"
}

dependencies {
    api(projects.core.model)
    implementation(projects.core.data)
    implementation(projects.core.ui)

    implementation(libs.androidx.media3.exoplayer)
    implementation(libs.androidx.media3.session)
    implementation(libs.androidx.media3.datasource.okhttp)
    implementation(libs.androidx.media3.ui.compose)

    implementation(libs.androidx.work.runtime.ktx)
    implementation(libs.androidx.hilt.work)
    ksp(libs.androidx.hilt.compiler)

    implementation(libs.androidx.compose.material.icons.extended)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.kotlinx.coroutines.android)

    testImplementation(libs.okhttp.mockwebserver)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.turbine)
}
