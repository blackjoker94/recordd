# Shizuku UID-2000 UserService instantiated via reflection in app_process
-keep class com.example.recordd.ShizukuShellCaptureService { *; }
-keep class com.example.recordd.IShellAudioCaptureService { *; }
-keep class com.example.recordd.IShellAudioCaptureService$** { *; }

# Shizuku API & Binder provider
-keep class rikka.shizuku.** { *; }
-dontwarn rikka.shizuku.**

# Preserve @Keep annotated classes and members
-keep @androidx.annotation.Keep class * { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}
