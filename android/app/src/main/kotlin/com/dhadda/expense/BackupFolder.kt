package com.dhadda.expense

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.system.ErrnoException
import android.system.OsConstants
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.io.IOException

/**
 * The folder auto backup writes to, chosen once by the user on Android's own
 * folder screen, and the list of the files this app made there. Only files on
 * that list are ever deleted.
 *
 * A new backup is written under a temporary name, checked and renamed before
 * an older one goes, so a save that is cut short leaves the last one whole.
 */
class BackupFolder(private val context: Context) {
    class Gone(message: String) : IOException(message)

    private val resolver get() = context.contentResolver
    private val prefs get() = context.getSharedPreferences("auto_backup", Context.MODE_PRIVATE)

    /** Keeps access to [tree] and returns its name. Another folder's files stay where they are. */
    fun use(tree: Uri): String {
        val name = name(tree) ?: throw Gone("The folder cannot be read")
        resolver.takePersistableUriPermission(tree, ACCESS)
        val old = prefs.getString("tree", null)
        if (old != tree.toString()) {
            old?.let { release(Uri.parse(it)) }
            prefs.edit().clear().putString("tree", tree.toString()).commit()
        }
        return name
    }

    /** Lets go of the folder. The files in it are the user's and stay. */
    fun forget() {
        prefs.getString("tree", null)?.let { release(Uri.parse(it)) }
        prefs.edit().clear().commit()
    }

    /** "ok", "gone" (no folder), or "empty" (the last backup was taken away). */
    fun check(): String {
        val tree = tree() ?: return "gone"
        if (name(tree) == null) return "gone"
        val last = files().lastOrNull() ?: return "empty"
        return if (exists(Uri.parse(last.second))) "ok" else "empty"
    }

    /** Saves [source] as [name], in place of [day]'s earlier one, and keeps the newest [keep]. */
    fun save(source: File, name: String, day: String, keep: Int) {
        val tree = tree() ?: throw Gone("No folder")
        if (name(tree) == null) throw Gone("The folder is not there")
        val parent = DocumentsContract.buildDocumentUriUsingTree(
            tree, DocumentsContract.getTreeDocumentId(tree),
        )
        // Left behind when Android stopped the app in the middle of a save.
        prefs.getString("part", null)?.let { delete(Uri.parse(it)) }

        val part = create(parent, "application/octet-stream", "$name.part")
        prefs.edit().putString("part", part.toString()).commit()
        val done = try {
            write(source, part)
            try {
                DocumentsContract.renameDocument(resolver, part, name) ?: part
            } catch (_: Exception) {
                // Some places cannot rename: write it once more under its name.
                val whole = create(parent, "application/json", name)
                try {
                    write(source, whole)
                } catch (e: Exception) {
                    delete(whole)
                    throw e
                }
                delete(part)
                whole
            }
        } catch (e: Exception) {
            delete(part)
            prefs.edit().remove("part").commit()
            throw e
        }

        val before = files()
        val now = before.filter { it.first != day } + (day to done.toString())
        val kept = now.takeLast(keep)
        // On the list before anything goes, so no file is ever lost track of.
        store((before + (day to done.toString())), null)
        for (file in before.filter { it !in kept }) delete(Uri.parse(file.second))
        store(kept, null)
    }

    private fun tree(): Uri? {
        val tree = prefs.getString("tree", null)?.let(Uri::parse) ?: return null
        val allowed = resolver.persistedUriPermissions.any {
            it.uri == tree && it.isReadPermission && it.isWritePermission
        }
        return if (allowed) tree else null
    }

    private fun name(tree: Uri): String? {
        val folder = DocumentsContract.buildDocumentUriUsingTree(
            tree, DocumentsContract.getTreeDocumentId(tree),
        )
        return try {
            resolver.query(folder, arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0).orEmpty() else null
            }
        } catch (_: Exception) {
            // Providers throw different things for a folder that is not there.
            null
        }
    }

    private fun exists(document: Uri): Boolean = try {
        resolver.query(document, arrayOf(Document.COLUMN_DOCUMENT_ID), null, null, null)
            ?.use { it.moveToFirst() } ?: false
    } catch (_: Exception) {
        false
    }

    private fun create(parent: Uri, mime: String, name: String): Uri =
        try {
            DocumentsContract.createDocument(resolver, parent, mime, name)
        } catch (e: FileNotFoundException) {
            throw Gone("${e.message}")
        } ?: throw IOException("Could not make a file there")

    private fun write(source: File, target: Uri) {
        val out = resolver.openOutputStream(target, "wt")
            ?: throw IOException("Could not write there")
        val written = out.use { stream ->
            val count = source.inputStream().use { it.copyTo(stream) }
            stream.flush()
            // On the disk, not only handed over: the older backup goes next.
            (stream as? FileOutputStream)?.fd?.sync()
            count
        }
        if (written != source.length()) throw IOException("The file is not complete")
    }

    private fun delete(document: Uri) {
        try {
            DocumentsContract.deleteDocument(resolver, document)
        } catch (_: Exception) {
            // Already taken away by the user.
        }
    }

    private fun release(tree: Uri) {
        try {
            resolver.releasePersistableUriPermission(tree, ACCESS)
        } catch (_: SecurityException) {
            // Already gone.
        }
    }

    /** Day to file, oldest first. */
    private fun files(): List<Pair<String, String>> {
        val rows = JSONArray(prefs.getString("files", "[]"))
        return (0 until rows.length()).map {
            val row = rows.getJSONObject(it)
            row.getString("day") to row.getString("uri")
        }
    }

    private fun store(files: List<Pair<String, String>>, part: String?) {
        val rows = JSONArray()
        for ((day, uri) in files) rows.put(JSONObject().put("day", day).put("uri", uri))
        prefs.edit().putString("files", rows.toString()).putString("part", part).commit()
    }

    companion object {
        private const val ACCESS =
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

        /** The Dart side's name for what went wrong. */
        fun code(e: Throwable): String = when {
            e is Gone || e is SecurityException -> "GONE"
            isFull(e) -> "FULL"
            else -> "BACKUP"
        }

        private fun isFull(e: Throwable?): Boolean =
            e != null &&
                ((e is ErrnoException && e.errno == OsConstants.ENOSPC) || isFull(e.cause))
    }
}
