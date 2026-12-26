# ProGuard / R8 keep rules for SCTV Android release builds.

# Preserve kotlinx.serialization generated serializers and Companion entry points.
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.AnnotationsKt

-keepclassmembers class kotlinx.serialization.json.** {
    *** Companion;
}
-keepclasseswithmembers class kotlinx.serialization.json.** {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep,includedescriptorclasses class com.sctv.dl.**$$serializer { *; }
-keepclassmembers class com.sctv.dl.** {
    *** Companion;
}
-keepclasseswithmembers class com.sctv.dl.** {
    kotlinx.serialization.KSerializer serializer(...);
}

# Preserve Media3 player and session classes accessed via reflection.
-keep class androidx.media3.** { *; }
-dontwarn androidx.media3.**

# Preserve Room generated database implementations.
-keep class * extends androidx.room.RoomDatabase
-keep @androidx.room.Entity class *
-dontwarn androidx.room.paging.**

# Keep OkHttp / Kotlin coroutines debug metadata quiet in release shrinking.
-dontwarn okhttp3.**
-dontwarn okio.**
