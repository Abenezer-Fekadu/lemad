package app.lemad

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.provider.Telephony
import android.view.WindowManager
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** What Dart asks of Android. There is one for the app on the screen, and one for work in the background. */
class Native(private val context: Context, messenger: BinaryMessenger, private val activity: Activity? = null) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "lemad/native").apply { setMethodCallHandler(this@Native) }
    private val main = Handler(Looper.getMainLooper())
    private var asking: Pair<Int, MethodChannel.Result>? = null
    private var picking: Pair<Int, MethodChannel.Result>? = null
    private var ready = false
    private var payload: String? = null
    var onReady: (() -> Unit)? = null

    /** A notification was tapped, or the app was opened by one. */
    fun opened(intent: Intent?) {
        val p = intent?.getStringExtra(Notifier.PAYLOAD) ?: return
        intent.removeExtra(Notifier.PAYLOAD)
        if (ready) channel.invokeMethod("opened", p) else payload = p
    }

    /** Android is through with a new version: null if it was called off, or else why it was not taken. */
    fun installed(problem: String?) {
        if (ready) channel.invokeMethod("installed", problem)
    }

    /** True if the Dart side is there to do [task]. It says so by [done] when it is through. */
    fun work(task: String, done: () -> Unit): Boolean {
        if (!ready) return false
        channel.invokeMethod("work", task, object : MethodChannel.Result {
            override fun success(result: Any?) = done()
            override fun error(code: String, message: String?, details: Any?) = done()
            override fun notImplemented() = done()
        })
        return true
    }

    fun answered(code: Int) {
        val (asked, result) = asking ?: return
        if (code != asked) return
        asking = null
        result.success(if (code == SMS) can(Manifest.permission.READ_SMS) else canNotify())
    }

    /** A folder or a picture was chosen, or none. */
    fun chosen(code: Int, ok: Boolean, uri: Uri?) {
        val (asked, result) = picking ?: return
        if (code != asked) return
        picking = null
        when {
            !ok -> result.success(null)
            code == FOLDER -> if (uri == null) result.success(null) else later(result) { Files.take(context, uri) }
            code == CAMERA -> read(result)
            uri == null -> result.success(null)
            else -> read(result) { Pictures.keep(context, uri) }
        }
    }

    /** Reading may take some seconds, and must not hold up what else is asked. */
    private fun read(result: MethodChannel.Result, first: () -> Unit = {}) = Thread {
        try {
            first()
            val r = Pictures.read(context)
            main.post { result.success(r) }
        } catch (e: Throwable) {
            main.post { result.error("failed", e.message, null) }
        }
    }.start()

    private fun pick(code: Int, what: Intent, result: MethodChannel.Result) {
        val a = activity ?: return result.success(null)
        picking?.second?.success(null)
        picking = code to result
        try {
            a.startActivityForResult(what, code)
        } catch (e: Exception) {
            picking = null
            result.error("failed", e.message, null)
        }
    }

    private fun can(p: String) = context.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED
    private fun canNotify() = NotificationManagerCompat.from(context).areNotificationsEnabled()

    /** What may keep Lemad from hearing of messages while it is closed. */
    private fun health(): Map<String, Any?> {
        val power = context.getSystemService(PowerManager::class.java)
        val limited = Build.VERSION.SDK_INT >= 28 && context.getSystemService(ActivityManager::class.java).isBackgroundRestricted
        return mapOf(
            "free" to (power.isIgnoringBatteryOptimizations(context.packageName) && !limited),
            "limited" to limited,
            "starts" to (Autostart.find(context) != null),
            "caught" to Daily.prefs(context).getLong("caught", 0),
        )
    }

    private fun ask(code: Int, permissions: Array<String>, result: MethodChannel.Result) {
        val a = activity ?: return result.success(false)
        asking?.second?.success(false)
        asking = code to result
        a.requestPermissions(permissions, code)
    }

    private fun <T> later(result: MethodChannel.Result, work: () -> T) = io.execute {
        try {
            val r = work()
            main.post { result.success(r) }
        } catch (e: Exception) {
            main.post { result.error("failed", e.message, null) }
        }
    }

    private fun start(result: MethodChannel.Result, intent: Intent) {
        try {
            (activity ?: context).startActivity(if (activity == null) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) else intent)
            result.success(true)
        } catch (e: Exception) {
            result.success(false)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ready" -> {
                ready = true
                result.success(payload)
                payload = null
                onReady?.invoke()
            }
            "canReadSms" -> result.success(can(Manifest.permission.READ_SMS) && can(Manifest.permission.RECEIVE_SMS))
            "askSms" -> ask(SMS, arrayOf(Manifest.permission.READ_SMS, Manifest.permission.RECEIVE_SMS), result)
            // After a second no, or while Android restricts the app, the question is not even shown.
            "smsBlocked" -> result.success(activity?.shouldShowRequestPermissionRationale(Manifest.permission.READ_SMS) == false)
            "canNotify" -> result.success(canNotify())
            "askNotify" -> if (Build.VERSION.SDK_INT >= 33) ask(NOTIFY, arrayOf(Manifest.permission.POST_NOTIFICATIONS), result) else result.success(true)
            "readInbox" -> later(result) { inbox((call.arguments as Number).toLong()) }
            "drainActs" -> later(result) { Queue.drainActs(context) }
            "dayDue" -> result.success(Daily.due(context))
            "dayTold" -> {
                Daily.told(context)
                result.success(null)
            }
            "health" -> result.success(health())
            "batterySettings" -> start(result, Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            "startSettings" -> Autostart.find(context)?.let { start(result, it) } ?: result.success(false)
            "notifySettings" -> start(result, Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName))
            "drain" -> later(result) { Queue.drain(context) }
            "notify" -> {
                Notifier.show(context, call.arguments as Map<*, *>)
                result.success(null)
            }
            "cancel" -> {
                Notifier.cancel(context, call.arguments as Int)
                result.success(null)
            }
            "schedule" -> {
                Daily.set(context, call.argument<Boolean>("on") == true, call.argument<Int>("minute") ?: 1260)
                result.success(null)
            }
            "secure" -> {
                activity?.window?.let {
                    if (call.arguments == true) it.addFlags(WindowManager.LayoutParams.FLAG_SECURE) else it.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                }
                result.success(null)
            }
            "appSettings" -> start(result, Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null)))
            "canInstall" -> result.success(!BuildConfig.PLAY && context.packageManager.canRequestPackageInstalls())
            "askInstall" -> start(result, Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.fromParts("package", context.packageName, null)))
            "install" -> if (BuildConfig.PLAY) result.notImplemented() else later(result) { Updater.install(context, call.arguments as String) }
            "fetch" -> if (BuildConfig.PLAY) result.notImplemented() else later(result) {
                Fetch.start(context, call.argument("url")!!, call.argument("name")!!, call.argument("title")!!, call.argument("about")!!)
                true
            }
            "fetched" -> later(result) { Fetch.look(context) }
            "unfetch" -> later(result) { Fetch.drop(context) }
            "widget" -> {
                Glance.says(context, call.arguments as Map<*, *>)
                result.success(null)
            }
            "canPin" -> result.success(Glance.canPin(context))
            "pin" -> result.success(Glance.pin(context))
            "pickFolder" -> pick(FOLDER, Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), result)
            "readPicture" -> when (call.arguments) {
                "camera" -> pick(CAMERA, Pictures.take(context), result)
                "shared" -> read(result)
                else -> pick(PICTURE, Pictures.choose(), result)
            }
            "keep" -> later(result) { Files.keep(context, call.argument("folder")!!, call.argument("name")!!, call.argument("bytes")!!) }
            "shareFile" -> io.execute {
                val send = try { Files.share(context, call.argument("name")!!, call.argument("mime")!!, call.argument("bytes")!!) } catch (e: Exception) { null }
                main.post { if (send == null) result.success(false) else start(result, send) }
            }
            "sdk" -> result.success(Build.VERSION.SDK_INT)
            "share" -> start(result, Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, call.arguments as String), null)
                // Not to Lemad itself, which takes in texts as well.
                .putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(ComponentName(context, OpenActivity::class.java))))
            "open" -> start(result, Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)))
            else -> result.notImplemented()
        }
    }

    private fun inbox(since: Long): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        context.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
            "${Telephony.Sms.DATE} > ?", arrayOf(since.toString()), "${Telephony.Sms.DATE} ASC, ${Telephony.Sms._ID} ASC",
        )?.use { c ->
            while (c.moveToNext()) {
                val sender = c.getString(0) ?: continue
                // What people write to each other is not even handed to the app.
                if (Queue.isPerson(sender)) continue
                out.add(mapOf("sender" to sender, "body" to (c.getString(1) ?: continue), "date" to c.getLong(2)))
            }
        }
        return out
    }

    companion object {
        private const val SMS = 71
        private const val NOTIFY = 72
        private const val FOLDER = 7300
        private const val PICTURE = 7301
        private const val CAMERA = 7302
        private val io = Executors.newSingleThreadExecutor()

        /** Whether someone looks at the app. Behind other apps, nothing may be opened. */
        @Volatile var shown = false

        /** The app on the screen, if it runs. */
        var ui: Native? = null
    }
}
