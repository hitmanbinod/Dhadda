package com.dhadda.expense

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.Executors

/**
 * Reads transaction SMS from the inbox for optional expense import.
 * Opt-in only: nothing is read until the user taps "Import from SMS".
 * Permission denial or provider errors answer with an error, never an empty list.
 */
class SmsBridge(private val activity: Activity) :
    PluginRegistry.RequestPermissionsResultListener {

    companion object {
        const val REQUEST_CODE = 0x5E55
        const val MAX_ROWS = 3000
        const val MAX_AT = 20

        // One for the process: the activity, and this bridge, are recreated.
        private val io = Executors.newSingleThreadExecutor()
    }

    // Calls made while the dialog is up are answered with it.
    private val pending = mutableListOf<MethodChannel.Result>()

    private fun granted() = ContextCompat.checkSelfPermission(
        activity,
        Manifest.permission.READ_SMS,
    ) == PackageManager.PERMISSION_GRANTED

    fun hasPermission(result: MethodChannel.Result) = result.success(granted())

    fun openSettings(result: MethodChannel.Result) {
        try {
            activity.startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", activity.packageName, null),
                ),
            )
            result.success(null)
        } catch (e: Exception) {
            result.error("SMS", "$e", null)
        }
    }

    fun ensurePermission(result: MethodChannel.Result) {
        if (granted()) {
            result.success(true)
            return
        }
        pending.add(result)
        if (pending.size > 1) return
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.READ_SMS),
            REQUEST_CODE,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val ok = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val waiting = pending.toList()
        pending.clear()
        waiting.forEach { it.success(ok) }
        return true
    }

    private val main = Handler(Looper.getMainLooper())

    /** Queries off the UI thread and answers on it. */
    fun readInbox(limit: Int, since: Long?, result: MethodChannel.Result) {
        io.execute {
            try {
                val rows = query(limit, since)
                main.post { result.success(rows) }
            } catch (e: Exception) {
                main.post { result.error("SMS", "$e", null) }
            }
        }
    }

    /** The messages within a second of [date], however old. */
    fun readAt(date: Long, result: MethodChannel.Result) {
        io.execute {
            try {
                val rows = select(
                    "${Telephony.Sms.DATE} BETWEEN ? AND ?",
                    arrayOf((date - 1000).toString(), (date + 1000).toString()),
                    MAX_AT,
                )
                main.post { result.success(rows) }
            } catch (e: Exception) {
                main.post { result.error("SMS", "$e", null) }
            }
        }
    }

    private fun query(limit: Int, since: Long?): List<Map<String, Any?>> {
        val oldest = System.currentTimeMillis() - 90L * 24 * 3600 * 1000
        val from = maxOf(since ?: oldest, oldest)
        return select(
            "${Telephony.Sms.DATE} >= ?",
            arrayOf(from.toString()),
            limit.coerceIn(1, MAX_ROWS),
        )
    }

    private fun select(
        where: String,
        args: Array<String>,
        cap: Int,
    ): List<Map<String, Any?>> {
        if (!granted()) {
            throw SecurityException("sms permission denied")
        }
        val out = mutableListOf<Map<String, Any?>>()
        val cursor = activity.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(
                Telephony.Sms._ID,
                Telephony.Sms.ADDRESS,
                Telephony.Sms.BODY,
                Telephony.Sms.DATE,
            ),
            where,
            args,
            "${Telephony.Sms.DATE} DESC",
        ) ?: throw IllegalStateException("no sms cursor")
        cursor.use {
            var n = 0
            while (it.moveToNext() && n < cap) {
                n++
                out.add(
                    mapOf(
                        // Columns in the order asked for above.
                        "id" to it.getString(0),
                        "sender" to (it.getString(1) ?: ""),
                        "body" to (it.getString(2) ?: ""),
                        "date" to it.getLong(3),
                    ),
                )
            }
        }
        return out
    }
}