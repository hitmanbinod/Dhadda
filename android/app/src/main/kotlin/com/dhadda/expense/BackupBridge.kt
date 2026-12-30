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
import kotlin.concurrent.thread

/**
 * Saves an exported backup where the user says, on Android's own Save screen.
 * No storage permission: the user picks the place, the app may write that one
 * file. Dart hands over a finished file (photos make it large), which is
 * copied and then checked by size.
 *
 * file_picker can save too, but it opens the target without truncating it:
 * saving over a longer backup would leave the old end behind the new one.
 */
class BackupBridge(private val activity: Activity) {
    private class Pending(val source: File, val result: MethodChannel.Result)

    companion object {
        private const val REQ_SAVE = 0x4D11

        // Kept outside the activity: Android may rebuild it behind the Save screen.
        private var pending: Pending? = null
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "expense/backup").setMethodCallHandler { call, result ->
            when (call.method) {
                "save" -> save(
                    File(call.argument<String>("path")!!),
                    call.argument<String>("name")!!,
                    call.argument<String>("mime")!!,
                    result,
                )
                else -> result.notImplemented()
            }
        }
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
        if (requestCode != REQ_SAVE) return false
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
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
