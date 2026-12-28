package app.lemad

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import java.io.File

/** Installs a new version of the app. Android only takes one that is signed with the same key. */
object Updater {
    fun install(context: Context, path: String): Boolean {
        val file = File(path)
        val info = context.packageManager.getPackageArchiveInfo(path, 0) ?: throw IllegalStateException("The file is not an app.")
        if (info.packageName != context.packageName) throw IllegalStateException("The file is another app.")
        val installer = context.packageManager.packageInstaller
        for (old in installer.mySessions) runCatching { installer.abandonSession(old.sessionId) }
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(context.packageName)
            setSize(file.length())
            // Without a question, once this version was installed by the app itself.
            if (Build.VERSION.SDK_INT >= 31) setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val id = installer.createSession(params)
        installer.openSession(id).use { s ->
            file.inputStream().use { from ->
                s.openWrite("app", 0, file.length()).use { to ->
                    from.copyTo(to, 1 shl 16)
                    s.fsync(to)
                }
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            s.commit(PendingIntent.getBroadcast(context, id, Intent(context, UpdateReceiver::class.java), flags).intentSender)
        }
        return true
    }
}

class UpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val ask = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
                // In the background nothing may be opened: the notification leads to the app, which asks again.
                if (!Native.shown) {
                    Notifier.show(context, mapOf("id" to 3, "channel" to "updates", "title" to context.getString(R.string.update_ready), "body" to context.getString(R.string.update_ready_about), "payload" to "update"))
                } else {
                    context.startActivity(ask.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                }
            }
            PackageInstaller.STATUS_SUCCESS -> {}
            PackageInstaller.STATUS_FAILURE_ABORTED -> Native.ui?.installed(null)
            else -> if (Native.shown && Native.ui != null) Native.ui?.installed(intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: context.getString(R.string.no_reason)) else Notifier.show(context, mapOf("id" to 3, "channel" to "updates", "title" to context.getString(R.string.update_failed), "body" to (intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: context.getString(R.string.no_reason)), "payload" to "update"))
        }
    }
}
