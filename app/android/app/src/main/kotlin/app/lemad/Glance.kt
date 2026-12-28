package app.lemad

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import java.time.LocalDate

/** The widget: what was spent today, and what is left of the budget. Dart writes the words, and this shows them. */
class Glance : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = ids.forEach { draw(context, manager, it) }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) = draw(context, manager, id)

    /** The first one: there may be nothing to show yet. */
    override fun onEnabled(context: Context) {
        if (!prefs(context).contains("day")) Runner.run(context, "widget")
    }

    companion object {
        private fun prefs(c: Context) = c.getSharedPreferences("glance", Context.MODE_PRIVATE)!!
        private fun me(c: Context) = ComponentName(c, Glance::class.java)
        private fun ids(c: Context) = AppWidgetManager.getInstance(c).getAppWidgetIds(me(c)) ?: IntArray(0)

        fun says(context: Context, a: Map<*, *>) {
            val p = prefs(context).edit()
            for (k in listOf("day", "title", "amount", "zero", "line", "add")) p.putString(k, a[k] as String?)
            p.putInt("share", (a["share"] as Number).toInt()).putBoolean("over", a["over"] == true).apply()
            draw(context)
        }

        fun draw(context: Context) {
            val m = AppWidgetManager.getInstance(context)
            ids(context).forEach { draw(context, m, it) }
        }

        /** Whether one is on the home screen that still speaks of another day. */
        fun old(context: Context) = ids(context).isNotEmpty() && prefs(context).getString("day", null) != "${LocalDate.now()}"

        fun canPin(context: Context) = AppWidgetManager.getInstance(context).isRequestPinAppWidgetSupported
        fun pin(context: Context) = AppWidgetManager.getInstance(context).requestPinAppWidget(me(context), null, null)

        private fun draw(context: Context, manager: AppWidgetManager, id: Int) {
            val p = prefs(context)
            val v = RemoteViews(context.packageName, R.layout.glance)
            val day = p.getString("day", null)
            val today = day == "${LocalDate.now()}"
            v.setTextViewText(R.id.title, p.getString("title", null) ?: context.getString(R.string.spent_today))
            // What was spent yesterday is not what was spent today.
            v.setTextViewText(R.id.amount, (if (today) p.getString("amount", null) else p.getString("zero", null)) ?: "–")
            v.setTextViewText(R.id.line, p.getString("line", null) ?: context.getString(R.string.open_first))
            val share = p.getInt("share", -1)
            val over = p.getBoolean("over", false)
            val high = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 200)
            v.setViewVisibility(R.id.bar, if (share >= 0 && !over && high >= 100) View.VISIBLE else View.GONE)
            v.setViewVisibility(R.id.bar_over, if (share >= 0 && over && high >= 100) View.VISIBLE else View.GONE)
            v.setViewVisibility(R.id.line, if (high >= 70) View.VISIBLE else View.GONE)
            v.setProgressBar(R.id.bar, 100, share.coerceAtLeast(0), false)
            v.setContentDescription(R.id.add, p.getString("add", null))
            v.setOnClickPendingIntent(R.id.all, open(context, 1, "day"))
            v.setOnClickPendingIntent(R.id.add, open(context, 2, "cash"))
            manager.updateAppWidget(id, v)
        }

        private fun open(context: Context, code: Int, payload: String): PendingIntent = PendingIntent.getActivity(
            context, code,
            Intent(context, MainActivity::class.java).setAction("app.lemad.$payload").putExtra(Notifier.PAYLOAD, payload).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
