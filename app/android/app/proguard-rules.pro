# WorkManager makes its database by name, which the shrinker does not see. Without this the app stops as it starts.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.ListenableWorker { <init>(android.content.Context, androidx.work.WorkerParameters); }
