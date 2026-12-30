package com.dhadda.expense

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors
import kotlin.concurrent.thread

/**
 * Saves an exported backup where the user says, on Android's own Save screen,
 * and auto backups in a folder picked the same way (see [BackupFolder]).
 * No storage permission: the user picks the place, the app may write only
 * there. Dart hands over a finished file (photos make it large), which is
 * copied and then checked by size.
 *
 * file_picker can save too, but it opens the target without truncating it:
 * saving over a longer backup would leave the old end behind the new one.
 */
class BackupBridge(private val activity: Activity) {
    private class Pending(val source: File, val result: MethodChannel.Result)

    companion object {
        private const val REQ_SAVE = 0x4D11
        private const val REQ_FOLDER = 0x4D12

        // Kept outside the activity: Android may rebuild it behind the Save screen.
        private var pending: Pending? = null
        private var picking: MethodChannel.Result? = null

        // One at a time, in order: a check never meets a half-done save.
        private val folderWork = Executors.newSingleThreadExecutor()
    }

    private val folder = BackupFolder(activity.applicationContext)

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "expense/backup").setMethodCallHandler { call, result ->
            when (call.method) {
                "save" -> save(
                    File(call.argument<String>("path")!!),
                    call.argument<String>("name")!!,
                    call.argument<String>("mime")!!,
                    result,
                )
                "pickFolder" -> pickFolder(result)
                "autoSave" -> onFolder(result) {
                    folder.save(
                        File(call.argument<String>("path")!!),
                        call.argument<String>("name")!!,
                        call.argument<String>("day")!!,
                        call.argument<Int>("keep")!!,
                    )
                    true
                }
                "checkFolder" -> onFolder(result) { folder.check() }
                "forgetFolder" -> onFolder(result) {
                    folder.forget()
                    true
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun onFolder(result: MethodChannel.Result, work: () -> Any) {
        folderWork.execute {
            val answer = runCatching(work)
            activity.runOnUiThread {
                answer.fold(
                    { result.success(it) },
                    { result.error(BackupFolder.code(it), "${it.message}", null) },
                )
            }
        }
    }

    private fun pickFolder(result: MethodChannel.Result) {
        if (picking != null) {
            result.error("BACKUP", "The folder screen is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
            // Where to start; a phone without it opens where it likes.
            putExtra(
                DocumentsContract.EXTRA_INITIAL_URI,
                DocumentsContract.buildDocumentUri(
                    "com.android.externalstorage.documents", "primary:Documents",
                ),
            )
        }
        picking = result
        try {
            activity.startActivityForResult(intent, REQ_FOLDER)
        } catch (e: ActivityNotFoundException) {
            picking = null
            result.error("NO_PICKER", "${e.message}", null)
        }
    }

    /** Dart gets the folder's name, or null when none was chosen. */
    private fun onFolderPicked(tree: Uri?) {
        val result = picking ?: return
        picking = null
        if (tree == null) result.success(null) else onFolder(result) { folder.use(tree) }
    }

    private fun save(source: File, name: String, mime: String, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("BACKUP", "A save is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mime
            putExtra(Intent.EXTRA_TITLE, name)
        }
        pending = Pending(source, result)
        try {
            activity.startActivityForResult(intent, REQ_SAVE)
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("NO_PICKER", "${e.message}", null)
        }
    }

    /** True when the result was this bridge's. Dart gets true (saved) or false (cancelled). */
    fun onResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (requestCode == REQ_FOLDER) {
            onFolderPicked(uri)
            return true
        }
        if (requestCode != REQ_SAVE) return false
        val job = pending
        pending = null
        if (job == null) {
            // The app was closed behind the Save screen: leave no empty file.
            uri?.let { removeEmpty(it) }
            return true
        }
        if (uri == null) {
            job.result.success(false)
            return true
        }
        thread(name = "backup-save") {
            val error = try {
                write(job.source, uri)
                null
            } catch (e: Exception) {
                removeEmpty(uri)
                e
            }
            activity.runOnUiThread {
                if (error == null) {
                    job.result.success(true)
                } else {
                    job.result.error("BACKUP", "${error.message}", null)
                }
            }
        }
        return true
    }

    private fun write(source: File, uri: Uri) {
        val out = activity.contentResolver.openOutputStream(uri, "wt")
            ?: throw IOException("No access to the chosen place")
        val written = out.use { target ->
            source.inputStream().use { it.copyTo(target) }
        }
        if (written != source.length()) throw IOException("The file is not complete")
    }

    /** Deletes the file the Save screen made, unless something is in it. */
    private fun removeEmpty(uri: Uri) {
        try {
            val first = activity.contentResolver.openInputStream(uri)?.use { it.read() }
            if (first == -1) {
                DocumentsContract.deleteDocument(activity.contentResolver, uri)
            }
        } catch (_: Exception) {
            // Not every place allows it; an empty file is then left behind.
        }
    }
}
