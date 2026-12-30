# Keep youtubedl-android and FFmpeg classes (FFmpeg is also loaded via reflection in MainActivity)
-keep class com.yausername.** { *; }
-keep class com.yausername.youtubedl_android.** { *; }
-keep class com.yausername.ffmpeg.** { *; }

# Keep archive extraction and JSON libraries used internally by youtubedl-android
-keep class org.apache.commons.compress.** { *; }
-keep class org.apache.commons.io.** { *; }
-keep class org.tukaani.xz.** { *; }
-keep class com.fasterxml.jackson.** { *; }

# Keep MainActivity and reflection metadata intact
-keep class com.ytdlp.downloader.MainActivity { *; }
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# Suppress harmless warnings from optional or platform references
-dontwarn com.yausername.**
-dontwarn org.apache.commons.compress.**
-dontwarn org.tukaani.xz.**
