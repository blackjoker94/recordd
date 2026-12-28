# Built-in UID-2000 audio daemon instantiated via app_process
-keep class com.example.recordd.ShellAudioDaemon { *; }

# Embedded ADB / Conscrypt / SPAKE2 / BouncyCastle
-keep class org.conscrypt.** { *; }
-dontwarn org.conscrypt.**
-keep class io.github.muntashirakon.adb.** { *; }
-dontwarn io.github.muntashirakon.adb.**
-keep class io.github.muntashirakon.crypto.spake2.** { *; }
-dontwarn org.bouncycastle.**

# Preserve @Keep annotated classes and members
-keep @androidx.annotation.Keep class * { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}
