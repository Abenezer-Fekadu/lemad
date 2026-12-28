package app.lemad

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import androidx.core.content.FileProvider
import java.io.File

/** Files that leave the app because the user wants them to. */
object Files {
    private const val KEEP = 7

    /** The folder may be written to from now on, also after a restart. */
    fun take(context: Context, tree: Uri): Map<String, String> {
        val r = context.contentResolver
        val rights = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        r.takePersistableUriPermission(tree, rights)
        val root = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val name = r.query(root, arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
        return mapOf("folder" to "$tree", "name" to (name ?: tree.lastPathSegment ?: "?"))
    }

    /** Writes a backup, and only when it is there takes away the oldest ones. */
    fun keep(context: Context, folder: String, name: String, bytes: ByteArray): Boolean {
        val r = context.contentResolver
        val tree = Uri.parse(folder)
        val top = DocumentsContract.getTreeDocumentId(tree)
        val file = DocumentsContract.createDocument(r, DocumentsContract.buildDocumentUriUsingTree(tree, top), "application/octet-stream", name) ?: return false
        try {
            r.openOutputStream(file, "w")!!.use { it.write(bytes) }
            // Read back, as a card can be full or broken without a word.
            if (r.openInputStream(file)?.use { it.readBytes().contentEquals(bytes) } != true) throw java.io.IOException("not whole")
        } catch (e: Exception) {
            try { DocumentsContract.deleteDocument(r, file) } catch (_: Exception) {}
            return false
        }
        // Only what this app wrote by this very name.
        val mine = Regex("""lemad-\d{4}-\d\d-\d\d-\d{6}\.lemad""")
        val all = ArrayList<Pair<String, String>>()
        try {
            r.query(DocumentsContract.buildChildDocumentsUriUsingTree(tree, top), arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME), null, null, null)?.use {
                while (it.moveToNext()) if (mine.matches(it.getString(1) ?: "")) all.add(it.getString(1) to it.getString(0))
            }
            all.sortedByDescending { it.first }.drop(KEEP).forEach { DocumentsContract.deleteDocument(r, DocumentsContract.buildDocumentUriUsingTree(tree, it.second)) }
        } catch (_: Exception) {
            // The new one is there, and that is what counts.
        }
        return true
    }

    /** Hands a file to an app that the user chooses. */
    fun share(context: Context, name: String, mime: String, bytes: ByteArray): Intent {
        val dir = File(context.cacheDir, "shared").apply {
            deleteRecursively()
            mkdirs()
        }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", File(dir, File(name).name).apply { writeBytes(bytes) })
        val send = Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = ClipData.newRawUri(name, uri)
        return Intent.createChooser(send, null)
    }
}
