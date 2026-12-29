# Fix AGP 9 R8 strictFullModeForKeepRules crash on startup:
# WorkManager 2.10.x pulls Room 2.6.1, whose consumer ProGuard rule only lists
# `-keep class * extends androidx.room.RoomDatabase` without `{ <init>(); }`.
# Room instantiates WorkDatabase_Impl reflectively, so missing `<init>()` crashes
# InitializationProvider before Flutter starts (NoSuchMethodException).
-keep class * extends androidx.room.RoomDatabase {
    void <init>();
}
-keep class androidx.work.impl.WorkDatabase_Impl {
    void <init>();
    *;
}
-keep class * extends androidx.work.ListenableWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}
-keep class androidx.startup.Initializer { *; }
-keep class * extends androidx.startup.Initializer {
    public <init>();
}

# Google ML Kit Text Recognition (offline receipt OCR)
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.vision.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**
