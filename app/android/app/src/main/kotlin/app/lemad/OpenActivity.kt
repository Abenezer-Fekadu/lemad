package app.lemad

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle

/**
 * What other apps open or share comes in here: links of groups, texts and pictures of receipts. It is never seen. It hands on to
 * the one MainActivity, as a second one inside of another app would work on the same data without knowing of the first.
 */
class OpenActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val again = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        val payload = if (savedInstanceState != null || again) null else try { take(intent) } catch (e: Exception) { null }
        packageManager.getLaunchIntentForPackage(packageName)?.let {
            if (payload != null) it.putExtra(Notifier.PAYLOAD, payload)
            startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        }
        finish()
    }

    private fun take(i: Intent): String? = when (i.action) {
        Intent.ACTION_VIEW -> i.dataString?.take(MOST)?.let { "link:$it" }
        Intent.ACTION_SEND -> if (i.type?.startsWith("image/") == true) {
            @Suppress("DEPRECATION")
            val from = if (Build.VERSION.SDK_INT >= 33) i.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java) else i.getParcelableExtra(Intent.EXTRA_STREAM)
            // Only what another app provides, and no file of Lemad itself.
            if (from != null && from.scheme == "content" && from.authority?.startsWith(packageName) == false) {
                // Without it, the page says that it could not be read.
                try { Pictures.keep(this, from) } catch (_: Exception) {}
                "picture"
            } else null
        } else i.getCharSequenceExtra(Intent.EXTRA_TEXT)?.let { "text:${it.take(MOST)}" }
        else -> null
    }

    private companion object {
        const val MOST = 60000
    }
}
