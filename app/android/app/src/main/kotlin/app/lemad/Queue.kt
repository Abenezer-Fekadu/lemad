package app.lemad

import android.content.Context
import org.json.JSONObject
import java.io.File

/** Messages that arrived and were not read yet. They are on disk, so that none is lost if Android stops the app. */
object Queue {
    private val person = Regex("^\\+?[\\d\\s()-]{9,}$")
    fun isPerson(sender: String) = person.matches(sender.trim())

    private fun file(context: Context) = File(context.noBackupFilesDir, "queue.jsonl")

    @Synchronized
    fun add(context: Context, sender: String, body: String, date: Long) =
        file(context).appendText(JSONObject().put("sender", sender).put("body", body).put("date", date).toString() + "\n")

    private fun acts(context: Context) = File(context.noBackupFilesDir, "acts.jsonl")

    fun isEmpty(context: Context) = !file(context).exists() && !acts(context).exists()

    /** What was pressed in a notification, and what was written there. */
    @Synchronized
    fun act(context: Context, act: String, text: String?) =
        acts(context).appendText(JSONObject().put("act", act).put("text", text ?: "").toString() + "\n")

    @Synchronized
    fun drainActs(context: Context): List<Map<String, String>> {
        val f = acts(context)
        if (!f.exists()) return emptyList()
        return f.readLines().mapNotNull {
            try {
                JSONObject(it).let { j -> mapOf("act" to j.getString("act"), "text" to j.getString("text")) }
            } catch (e: Exception) {
                null
            }
        }.also { f.delete() }
    }

    @Synchronized
    fun drain(context: Context): List<Map<String, Any?>> {
        val f = file(context)
        if (!f.exists()) return emptyList()
        val out = f.readLines().mapNotNull {
            try {
                val j = JSONObject(it)
                mapOf("sender" to j.getString("sender"), "body" to j.getString("body"), "date" to j.getLong("date"))
            } catch (e: Exception) {
                null
            }
        }
        f.delete()
        return out
    }
}
