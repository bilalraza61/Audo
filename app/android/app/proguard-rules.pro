# ---------------------------------------------------------------------------
# Plugins with Android code that is reached by reflection or from the system
# (media session, TTS callbacks). Keep them so RELEASE builds behave like debug.
# ---------------------------------------------------------------------------
-keep class com.ryanheise.audioservice.** { *; }
-keep class com.ryanheise.audio_session.** { *; }
-keep class com.eyedeadevelopment.fluttertts.** { *; }

# ---------------------------------------------------------------------------
# Privacy: drop verbose/debug/info logging from release builds, so nothing
# about what is being read ends up in the system log.
# ---------------------------------------------------------------------------
-assumenosideeffects class android.util.Log {
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
