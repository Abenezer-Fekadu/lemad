package app.lemad

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

object Notifier {
    const val PAYLOAD = "payload"
    private val channels = mapOf(
        "transactions" to Triple(R.string.transactions, R.string.transactions_about, NotificationManager.IMPORTANCE_DEFAULT),
        "daily" to Triple(R.string.daily, R.string.daily_about, NotificationManager.IMPORTANCE_DEFAULT),
        "budgets" to Triple(R.string.budgets, R.string.budgets_about, NotificationManager.IMPORTANCE_DEFAULT),
        "extractors" to Triple(R.string.extractors, R.string.extractors_about, NotificationManager.IMPORTANCE_LOW),
        "updates" to Triple(R.string.updates, R.string.updates_about, NotificationManager.IMPORTANCE_LOW),
    )

    private fun channel(context: Context, id: String): String {
        val (name, about, importance) = channels[id] ?: return channel(context, "transactions")
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(id, context.getString(name), importance).apply { description = context.getString(about) },
            )
        }
        return id
    }

    fun show(context: Context, a: Map<*, *>) {
        val id = (a["id"] as Number).toInt()
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName)!!
            .putExtra(PAYLOAD, a["payload"] as String?).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val text = a["body"] as String
        val b = NotificationCompat.Builder(context, channel(context, a["channel"] as String))
            .setSmallIcon(R.drawable.ic_note)
            .setColor(0xff0e5a43.toInt())
            .setContentTitle(a["title"] as String)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setContentIntent(PendingIntent.getActivity(context, id, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .setAutoCancel(true)
            // On a locked screen it says that something happened, and not how much.
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
        (a["bank"] as String?)?.let { logo(context, it) }?.let(b::setLargeIcon)
        if (a["channel"] == "transactions") b.setGroup("transactions")
        try {
            NotificationManagerCompat.from(context).notify(id, b.build())
        } catch (e: SecurityException) {
            // Notifications are not allowed. The app shows the same.
        }
    }

    /// The logo that the app shows for the bank too, or null if there is none.
    private fun logo(context: Context, bank: String) = try {
        context.assets.open("flutter_assets/assets/banks/$bank.png").use(BitmapFactory::decodeStream)
    } catch (e: java.io.IOException) {
        null
    }

    fun cancel(context: Context, id: Int) = NotificationManagerCompat.from(context).cancel(id)

    fun working(context: Context): Notification =
        NotificationCompat.Builder(context, channel(context, "extractors")).setSmallIcon(R.drawable.ic_note).setContentTitle(context.getString(R.string.reading)).setSilent(true).build()
}
