plugins {
    alias(libs.plugins.sctv.jvm.library)
    alias(libs.plugins.kotlin.serialization)
}

dependencies {
    implementation(libs.kotlinx.serialization.core)
    implementation(libs.pinyin4j)
}
