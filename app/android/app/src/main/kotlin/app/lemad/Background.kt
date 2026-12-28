package app.lemad

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import androidx.core.app.RemoteInput
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import java.util.Calendar
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * Hands work to the Dart side: to the app on the screen if there is one, and otherwise to one without a screen, which
 * is started for it and goes away soon after. All of it runs on the main thread.
 */
object Runner {
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var native: Native? = null
    private var open = 0
    private val waiting = ArrayDeque<Pair<String, () -> Unit>>()

    fun run(context: Context, task: String, done: () -> Unit = {}) {
        val app = context.applicationContext
        main.post {
            if (Native.ui?.work(task, done) == true) return@post
            // Someone else may have taken them by now.
            if (task == "messages" && Queue.isEmpty(app)) return@post done()
            open++
            var over = false
            val end = {
                if (!over) {
                    over = true
                    open--
                    done()
                    main.postDelayed(::rest, 3000)
                }
            }
            main.postDelayed(end, LIMIT)
            val n = native
            if (n == null || !n.work(task, end)) waiting.add(task to end)
            if (engine == null) start(app, end)
        }
    }

    private fun start(app: Context, failed: () -> Unit) = try {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationComplete(app, null)
        val e = FlutterEngine(app)
        engine = e
        native = Native(app, e.dartExecutor.binaryMessenger).also { n ->
            n.onReady = {
                while (waiting.isNotEmpty()) waiting.removeFirst().let { (task, end) -> n.work(task, end) }
            }
        }
        e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "background"))
    } catch (x: Exception) {
        failed()
    }

    private fun rest() {
        if (open > 0) return
        waiting.clear()
        engine?.destroy()
        engine = null
        native = null
    }

    private const val LIMIT = 150_000L
}

/** Keeps the app awake while [task] is done, for as long as Android lets a receiver. What is left, a worker does. */
private fun BroadcastReceiver.now(context: Context, task: String) {
    val pending = goAsync()
    var over = false
    val end = {
        if (!over) {
            over = true
            pending.finish()
        }
    }
    Handler(Looper.getMainLooper()).postDelayed(end, 9000)
    Runner.run(context, task) { end() }
}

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
        if (!any) return
        Daily.prefs(context).edit().putLong("caught", System.currentTimeMillis()).apply()
        // First, as this app may be stopped at any time from here on.
        Background.soon(context)
        now(context, "messages")
    }
}

/** A button of a notification was pressed, or a note was written in it. */
class ActReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val act = intent.getStringExtra(Notifier.ACT) ?: return
        Queue.act(context, act, RemoteInput.getResultsFromIntent(intent)?.getCharSequence(Notifier.TEXT)?.toString())
        Background.soon(context)
        now(context, "messages")
    }
}

/** What Android runs when it suits it. Most of the time there is nothing left to do, and Dart is not even started. */
class Background(context: Context, params: WorkerParameters) : Worker(context, params) {
    override fun doWork(): Result {
        when (val task = inputData.getString("task")) {
            "watch" -> {
                // Some phones do not hand messages to apps that are closed. This finds them in the inbox.
                val last = newest()
                val seen = Daily.prefs(applicationContext).getLong("seen", -1)
                if (last > seen) {
                    run("look")
                    Daily.prefs(applicationContext).edit().putLong("seen", last).apply()
                }
                if (Daily.due(applicationContext)) run("day")
                // After midnight, the widget begins a new day.
                if (Glance.old(applicationContext)) run("widget")
            }
            null -> run("messages")
            else -> run(task)
        }
        return Result.success()
    }

    private fun run(task: String) {
        val done = CountDownLatch(1)
        Runner.run(applicationContext, task) { done.countDown() }
        done.await(3, TimeUnit.MINUTES)
    }

    /** The number of the newest message that is not from a person, or -1. */
    private fun newest(): Long {
        val c = applicationContext
        if (c.checkSelfPermission(Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) return -1
        return try {
            c.contentResolver.query(Telephony.Sms.Inbox.CONTENT_URI, arrayOf(Telephony.Sms._ID, Telephony.Sms.ADDRESS), null, null, "${Telephony.Sms._ID} DESC LIMIT 60")?.use {
                while (it.moveToNext()) if (!Queue.isPerson(it.getString(1) ?: continue)) return it.getLong(0)
                -1L
            } ?: -1L
        } catch (e: Exception) {
            -1L
        }
    }

    companion object {
        private fun work(task: String) = workDataOf("task" to task)

        /** For what a receiver did not finish. */
        fun soon(context: Context) {
            WorkManager.getInstance(context).enqueueUniqueWork(
                "lemad-messages", ExistingWorkPolicy.REPLACE,
                OneTimeWorkRequestBuilder<Background>().setInputData(work("messages")).setInitialDelay(20, TimeUnit.SECONDS).build(),
            )
        }

        /** New extractors and a new version, when there is a connection. */
        fun upkeep(context: Context) {
            WorkManager.getInstance(context).enqueueUniqueWork(
                "lemad-upkeep", ExistingWorkPolicy.KEEP,
                OneTimeWorkRequestBuilder<Background>().setInputData(work("upkeep"))
                    .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()).build(),
            )
        }

        fun watch(context: Context, on: Boolean) = WorkManager.getInstance(context).let {
            if (!on) it.cancelUniqueWork("lemad-watch")
            else it.enqueueUniquePeriodicWork(
                "lemad-watch", ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<Background>(15, TimeUnit.MINUTES).setInputData(work("watch")).build(),
            )
        }
    }
}

/** Once a day: the summary, a look for messages that were missed, for new extractors and for a new version. */
class Daily : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Alarms do not survive a restart or an update.
        arm(context)
        if (intent.action == ACTION) Background.upkeep(context)
        if (due(context)) now(context, "day")
    }

    companion object {
        private const val ACTION = "app.lemad.DAILY"
        fun prefs(c: Context) = c.getSharedPreferences("daily", Context.MODE_PRIVATE)!!

        fun set(context: Context, on: Boolean, minute: Int) {
            val p = prefs(context)
            // At another time, the day is told once more.
            if (p.getInt("minute", 1260) != minute) p.edit().remove("told").apply()
            p.edit().putBoolean("on", on).putInt("minute", minute).apply()
            arm(context)
        }

        private fun today() = Calendar.getInstance().let { it.get(Calendar.YEAR) * 1000 + it.get(Calendar.DAY_OF_YEAR) }

        /** Whether the time has come today, and the day was not told yet. */
        fun due(context: Context): Boolean {
            val p = prefs(context)
            val c = Calendar.getInstance()
            return p.getBoolean("on", false) && c.get(Calendar.HOUR_OF_DAY) * 60 + c.get(Calendar.MINUTE) >= p.getInt("minute", 1260) && p.getInt("told", 0) != today()
        }

        fun told(context: Context) = prefs(context).edit().putInt("told", today()).apply()

        private fun arm(context: Context) {
            val on = prefs(context).getBoolean("on", false)
            Background.watch(context, on)
            val alarms = context.getSystemService(AlarmManager::class.java)
            val pending = PendingIntent.getBroadcast(context, 0, Intent(context, Daily::class.java).setAction(ACTION), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            if (!on) return alarms.cancel(pending)
            val minute = prefs(context).getInt("minute", 1260)
            val at = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, minute / 60)
                set(Calendar.MINUTE, minute % 60)
                set(Calendar.SECOND, 0)
                if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
            }.timeInMillis
            // From Android 12 on, an exact alarm needs a permission that is meant for clocks.
            if (Build.VERSION.SDK_INT < 31) alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
            else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
        }
    }
}
