package app.lemad

import android.app.DownloadManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import java.io.File

/**
 * Gets a new version through the download service of Android. It goes on while Lemad is closed, waits out a lost
 * connection, and what it got is still there when Lemad comes back.
 */
object Fetch {
    private const val ID = "id"
    private const val ABOUT = "about"

    fun prefs(context: Context) = context.getSharedPreferences("fetch", Context.MODE_PRIVATE)
    private fun manager(context: Context) = context.getSystemService(DownloadManager::class.java)
    private fun folder(context: Context) = File(context.getExternalFilesDir(null) ?: throw IllegalStateException("There is no room for files."), "updates")

    /** [about] is what Dart wants to know again later. */
    fun start(context: Context, url: String, name: String, title: String, about: String) {
        drop(context)
        val file = File(folder(context).apply { mkdirs() }, name)
        val id = manager(context).enqueue(
            DownloadManager.Request(Uri.parse(url))
                .setTitle(title)
                .setMimeType("application/vnd.android.package-archive")
                .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE)
                .setAllowedOverMetered(true)
                .setAllowedOverRoaming(true)
                .setDestinationUri(Uri.fromFile(file)),
        )
        prefs(context).edit().putLong(ID, id).putString(ABOUT, about).putString("path", file.path).commit()
    }

    /** How far it is, or null if nothing was asked for. */
    fun look(context: Context): Map<String, Any?>? {
        val p = prefs(context)
        val id = p.getLong(ID, -1)
        if (id < 0) return null
        manager(context).query(DownloadManager.Query().setFilterById(id))?.use { c ->
            if (!c.moveToFirst()) return@use
            fun long(column: String) = c.getLong(c.getColumnIndexOrThrow(column))
            val state = when (long(DownloadManager.COLUMN_STATUS).toInt()) {
                DownloadManager.STATUS_SUCCESSFUL -> "done"
                DownloadManager.STATUS_FAILED -> "failed"
                DownloadManager.STATUS_PAUSED -> "waiting"
                DownloadManager.STATUS_PENDING -> "asked"
                else -> "running"
            }
            val path = p.getString("path", null)
            if (state == "done" && (path == null || !File(path).exists())) return@use
            return mapOf(
                "state" to state,
                "about" to p.getString(ABOUT, null),
                "path" to path,
                "got" to long(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR),
                "total" to long(DownloadManager.COLUMN_TOTAL_SIZE_BYTES),
            )
        }
        // It was taken away in the list of downloads.
        drop(context)
        return null
    }

    fun drop(context: Context) {
        val id = prefs(context).getLong(ID, -1)
        if (id >= 0) runCatching { manager(context).remove(id) }
        prefs(context).edit().clear().commit()
        runCatching { folder(context).listFiles()?.forEach { it.delete() } }
        // Where versions before 1.4 kept it.
        runCatching { File(context.cacheDir, "updates").deleteRecursively() }
    }
}

/** Says that a new version is there, if it arrived while Lemad was closed. */
class FetchReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != DownloadManager.ACTION_DOWNLOAD_COMPLETE) return
        val id = intent.getLongExtra(DownloadManager.EXTRA_DOWNLOAD_ID, -2)
        if (id != Fetch.prefs(context).getLong("id", -1) || Native.shown) return
        if (Fetch.look(context)?.get("state") != "done") return
        Notifier.show(context, mapOf("id" to 3, "channel" to "updates", "title" to context.getString(R.string.update_ready), "body" to context.getString(R.string.update_ready_about), "payload" to "update"))
    }
}
