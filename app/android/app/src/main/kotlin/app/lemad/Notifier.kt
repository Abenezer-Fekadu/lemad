package app.lemad

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.RemoteInput

object Notifier {
    const val PAYLOAD = "payload"
    const val ACT = "act"
    const val TEXT = "text"
    private val channels = mapOf(
        "transactions" to Triple(R.string.transactions, R.string.transactions_about, NotificationManager.IMPORTANCE_HIGH),
        "daily" to Triple(R.string.daily, R.string.daily_about, NotificationManager.IMPORTANCE_DEFAULT),
        "budgets" to Triple(R.string.budgets, R.string.budgets_about, NotificationManager.IMPORTANCE_DEFAULT),
        "extractors" to Triple(R.string.extractors, R.string.extractors_about, NotificationManager.IMPORTANCE_LOW),
        "updates" to Triple(R.string.updates, R.string.updates_about, NotificationManager.IMPORTANCE_LOW),
    )

    private fun channel(context: Context, id: String): String {
        val (name, about, importance) = channels[id] ?: return channel(context, "transactions")
        // How loud a channel is stays as it was made. This one was too quiet to be seen, so it is made anew.
        val key = if (id == "transactions") "money" else id
        val m = context.getSystemService(NotificationManager::class.java)
        if (id == "transactions") m.deleteNotificationChannel(id)
        m.createNotificationChannel(NotificationChannel(key, context.getString(name), importance).apply { description = context.getString(about) })
        return key
    }

    fun show(context: Context, a: Map<*, *>) {
        val id = (a["id"] as Number).toInt()
        val text = a["body"] as String
        val b = NotificationCompat.Builder(context, channel(context, a["channel"] as String))
            .setSmallIcon(R.drawable.ic_note)
            .setColor(0xff0e5a43.toInt())
            .setContentTitle(a["title"] as String)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(a["more"] as String? ?: text))
            .setContentIntent(open(context, id, a["payload"] as String?))
            .setAutoCancel(true)
            // Each on its own: Android bundles the rest, and hides their buttons.
            .setGroup("$id")
            // On a locked screen it says that something happened, and not how much.
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
        (a["bank"] as String?)?.let { logo(context, it) }?.let(b::setLargeIcon)
        (a["when"] as Number?)?.let { b.setWhen(it.toLong()).setShowWhen(true) }
        // One that only says what was just done to it.
        if (a["quiet"] == true) b.setSilent(true).setOnlyAlertOnce(true)
        if (a["channel"] == "transactions") b.setPriority(NotificationCompat.PRIORITY_HIGH)
        (a["actions"] as List<*>?)?.forEachIndexed { i, x -> b.addAction(action(context, id * 8 + i, x as Map<*, *>)) }
        try {
            NotificationManagerCompat.from(context).notify(id, b.build())
        } catch (e: SecurityException) {
            // Notifications are not allowed. The app shows the same.
        }
    }

    private fun open(context: Context, code: Int, payload: String?): PendingIntent = PendingIntent.getActivity(
        context, code,
        context.packageManager.getLaunchIntentForPackage(context.packageName)!!.putExtra(PAYLOAD, payload).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun action(context: Context, code: Int, x: Map<*, *>): NotificationCompat.Action {
        val title = x["title"] as String
        (x["open"] as String?)?.let { return NotificationCompat.Action.Builder(0, title, open(context, code, it)).build() }
        val hint = x["hint"] as String?
        // What is written comes with the intent, so Android has to be able to change that one.
        val change = if (hint != null && Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else if (hint != null) 0 else PendingIntent.FLAG_IMMUTABLE
        val pending = PendingIntent.getBroadcast(context, code, Intent(context, ActReceiver::class.java).putExtra(ACT, x["act"] as String), PendingIntent.FLAG_UPDATE_CURRENT or change)
        return NotificationCompat.Action.Builder(0, title, pending).apply {
            if (hint != null) addRemoteInput(RemoteInput.Builder(TEXT).setLabel(hint).build())
            setAllowGeneratedReplies(false)
        }.build()
    }

    /// The logo that the app shows for the bank too, or null if there is none.
    private fun logo(context: Context, bank: String) = try {
        context.assets.open("flutter_assets/assets/banks/$bank.png").use(BitmapFactory::decodeStream)
    } catch (e: java.io.IOException) {
        null
    }

    fun cancel(context: Context, id: Int) = NotificationManagerCompat.from(context).cancel(id)
}
