package com.dhadda.expense

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.provider.Telephony
import org.json.JSONObject
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Told when an SMS arrives, and only while "Ask right away" is on: the
 * component is disabled otherwise. Dhadda knows a message by the inbox's own
 * date, so this waits for the row and passes on that date, never the text.
 */
class SmsReceiver : BroadcastReceiver() {
    private companion object {
        const val STEP_MS = 300L
        const val LOOK_MS = 6_000L
        const val RECENT_MS = 10 * 60_000L
        val io = Executors.newSingleThreadExecutor()
        val space = Regex("""\s+""")

        fun plain(s: String) = s.replace(space, " ").trim()
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION || !AskWorker.on(context)) return
        // A long message arrives in parts.
        val messages = try {
            Telephony.Sms.Intents.getMessagesFromIntent(intent)
                .orEmpty()
                .groupBy { it.originatingAddress.orEmpty() }
                .map { (sender, parts) -> sender to parts.joinToString("") { it.messageBody.orEmpty() } }
                .filter { (_, body) -> body.any { it.isDigit() } }
        } catch (_: Exception) {
            return
        }
        if (messages.isEmpty()) return
        val app = context.applicationContext
        val done = goAsync().finisher()
        io.execute {
            val dates = find(app, messages)
            if (dates.isEmpty()) {
                done()
                return@execute
            }
            val left = AtomicInteger(dates.size)
            for (date in dates) {
                AskWorker.submit(app, JSONObject().put("do", "arrived").put("date", date)) {
                    if (left.decrementAndGet() == 0) done()
                }
            }
        }
    }

    /** The inbox dates of [messages], as they appear there; gives up silently. */
    private fun find(c: Context, messages: List<Pair<String, String>>): List<Long> {
        val wanted = messages.map { (sender, body) -> sender to plain(body) }.toMutableList()
        val found = mutableListOf<Long>()
        val end = SystemClock.uptimeMillis() + LOOK_MS
        try {
            while (wanted.isNotEmpty() && SystemClock.uptimeMillis() < end) {
                c.contentResolver.query(
                    Telephony.Sms.Inbox.CONTENT_URI,
                    arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE),
                    "${Telephony.Sms.DATE} >= ?",
                    arrayOf((System.currentTimeMillis() - RECENT_MS).toString()),
                    "${Telephony.Sms.DATE} DESC",
                )?.use {
                    while (wanted.isNotEmpty() && it.moveToNext()) {
                        val row = (it.getString(0) ?: "") to plain(it.getString(1) ?: "")
                        if (wanted.remove(row)) found.add(it.getLong(2))
                    }
                }
                if (wanted.isNotEmpty()) Thread.sleep(STEP_MS)
            }
        } catch (_: Exception) {
            // No permission to read the inbox, or no inbox.
        }
        return found
    }
}
