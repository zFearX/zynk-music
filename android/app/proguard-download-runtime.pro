# Release instrumentation calls these same engine APIs. Keep their behavior
# available for the test APK; names may still be mapped/obfuscated by R8.
-keepclassmembers,allowobfuscation class com.zynk.zynk_music.NativeYoutubeDownloads {
    <init>(...);
    void initialize*(...);
    void close();
}
-keepclassmembers,allowobfuscation class com.yausername.youtubedl_android.YoutubeDL {
    *** INSTANCE;
    *** execute*(...);
}
-keepclassmembers,allowobfuscation class com.yausername.youtubedl_android.YoutubeDLRequest {
    <init>(...);
    *** addOption(...);
}
-keepclassmembers,allowobfuscation class com.yausername.youtubedl_android.YoutubeDLResponse {
    *** getOut();
}
