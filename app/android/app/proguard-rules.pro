# WorkManager makes its database by name, which the shrinker does not see. Without this the app stops as it starts.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.ListenableWorker { <init>(android.content.Context, androidx.work.WorkerParameters); }
# The reader of pictures finds its parts by name, and makes them without arguments. Without this no picture can be read.
-keep class * implements com.google.firebase.components.ComponentRegistrar { <init>(); }
