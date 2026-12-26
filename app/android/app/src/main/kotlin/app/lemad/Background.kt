package app.lemad

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.ForegroundInfo
import androidx.work.workDataOf
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import java.util.Calendar
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Android calls this for each message that arrives, whether or not the app is open. */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        var any = false
        // Long messages come in parts, which belong together by their sender.
        for ((sender, all) in parts.filterNotNull().groupBy { it.displayOriginatingAddress ?: "" }) {
            if (sender.isEmpty() || Queue.isPerson(sender)) continue
            Queue.add(context, sender, all.joinToString("") { it.displayMessageBody ?: "" }, System.currentTimeMillis())
            any = true
        }
        if (any && Native.ui?.arrived() != true) Background.run(context, "messages")
    }
}

/** Runs the Dart side without a screen. */
class Background(context: Context, params: WorkerParameters) : Worker(context, params) {
    private var engine: FlutterEngine? = null

    override fun doWork(): Result {
        val task = inputData.getString("task") ?: "messages"
        val done = CountDownLatch(1)
        val main = Handler(Looper.getMainLooper())
        main.post {
            try {
                if (Native.ui?.arrived() == true && task == "messages") {
                    done.countDown()
                    return@post
                }
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(applicationContext)
                loader.ensureInitializationComplete(applicationContext, null)
                val e = FlutterEngine(applicationContext)
                engine = e
                Native(applicationContext, e.dartExecutor.binaryMessenger).onDone = { done.countDown() }
                e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "background"), listOf(task))
            } catch (x: Exception) {
                done.countDown()
            }
        }
        done.await(4, TimeUnit.MINUTES)
        main.post { engine?.destroy() }
        return Result.success()
    }

    // Before Android 12, urgent work is shown while it runs.
    override fun getForegroundInfo() = ForegroundInfo(1, Notifier.working(applicationContext))

    companion object {
        fun run(context: Context, task: String) {
            WorkManager.getInstance(context).enqueueUniqueWork(
                "lemad-$task", ExistingWorkPolicy.APPEND_OR_REPLACE,
                OneTimeWorkRequestBuilder<Background>().setInputData(workDataOf("task" to task)).setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST).build(),
            )
        }
    }
}

/** Once a day: the summary, a look for messages that were missed, for new extractors and for a new version. */
class Daily : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION) Background.run(context, "daily")
        // Alarms do not survive a restart or an update.
        arm(context)
    }

    companion object {
        private const val ACTION = "app.lemad.DAILY"
        private fun prefs(c: Context) = c.getSharedPreferences("daily", Context.MODE_PRIVATE)

        fun set(context: Context, on: Boolean, minute: Int) {
            prefs(context).edit().putBoolean("on", on).putInt("minute", minute).apply()
            arm(context)
        }

        private fun arm(context: Context) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val pending = PendingIntent.getBroadcast(context, 0, Intent(context, Daily::class.java).setAction(ACTION), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            if (!prefs(context).getBoolean("on", false)) return alarms.cancel(pending)
            val minute = prefs(context).getInt("minute", 1260)
            val at = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, minute / 60)
                set(Calendar.MINUTE, minute % 60)
                set(Calendar.SECOND, 0)
                if (timeInMillis <= System.currentTimeMillis() + 30_000) add(Calendar.DAY_OF_YEAR, 1)
            }
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at.timeInMillis, pending)
        }
    }
}
