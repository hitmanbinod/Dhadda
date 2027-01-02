package com.dhadda.expense

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * The notification about one payment, one per tag. Dart says what it reads;
 * each button carries the job it does. Nothing here is logged.
 */
object AskNotification {
    private const val ID = 1
    private const val ASKS = "payment_asks"
    private const val ADDED = "payment_added"
    private const val EXTRA_ASKS = "dhadda.asks"
    private const val EXTRA_UNDO = "dhadda.undo"

    /** The intent extra holding a job as JSON. */
    const val EXTRA_JOB = "job"

    fun allowed(c: Context): Boolean {
        val manager = NotificationManagerCompat.from(c)
        if (!manager.areNotificationsEnabled()) return false
        val channel = manager.getNotificationChannelCompat(ASKS) ?: return true
        return channel.importance != NotificationManagerCompat.IMPORTANCE_NONE
    }

    private fun channels(c: Context) {
        fun channel(id: String, name: String, importance: Int) =
            NotificationChannelCompat.Builder(id, importance).setName(name).build()
        NotificationManagerCompat.from(c).createNotificationChannelsCompat(
            listOf(
                channel(ASKS, "Payment questions", NotificationManagerCompat.IMPORTANCE_HIGH),
                channel(ADDED, "Payments added", NotificationManagerCompat.IMPORTANCE_LOW),
            ),
        )
    }

    fun show(c: Context, n: Map<*, *>) {
        val tag = n["tag"] as? String ?: return
        fun text(key: String) = n[key] as? String ?: ""
        val asks = n["asks"] == true
        val silent = n["silent"] == true
        val timeout = (n["timeoutMs"] as? Number)?.toLong() ?: 0L
        channels(c)
        val channel = if (asks || silent) ASKS else ADDED
        val colour = ContextCompat.getColor(c, R.color.wg_brand)
        fun builder() = NotificationCompat.Builder(c, channel)
            .setSmallIcon(R.drawable.ic_stat_dhadda)
            .setColor(colour)
        val b = builder()
            .setContentTitle(text("title"))
            .setContentText(text("text"))
            .setOnlyAlertOnce(true)
            .setSilent(silent)
            .setAutoCancel(false)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            // A locked phone says only that there was a payment.
            .setPublicVersion(builder().setContentTitle(text("publicTitle")).build())
            .addExtras(
                Bundle().apply {
                    putBoolean(EXTRA_ASKS, asks)
                    putBoolean(EXTRA_UNDO, n["undo"] == true)
                },
            )
        if (text("big").isNotEmpty()) {
            b.setStyle(NotificationCompat.BigTextStyle().bigText(text("big")))
        }
        if (timeout > 0) b.setTimeoutAfter(timeout)
        (n["tap"] as? String)?.let { b.setContentIntent(open(c, tag, "tap", it)) }
        (n["actions"] as? List<*>).orEmpty().forEachIndexed { i, each ->
            val action = each as? Map<*, *> ?: return@forEachIndexed
            val job = action["job"] as? String ?: return@forEachIndexed
            // Android 12 lets no receiver start an activity: one that opens a
            // screen goes there directly.
            val to = if (action["open"] == true) {
                open(c, tag, "$i", job)
            } else {
                PendingIntent.getBroadcast(
                    c,
                    0,
                    Intent(c, AskReceiver::class.java).setData(uri(tag, "$i")).putExtra(EXTRA_JOB, job),
                    FLAGS,
                )
            }
            b.addAction(
                NotificationCompat.Action.Builder(0, action["label"] as? String ?: "", to)
                    .setAuthenticationRequired(true)
                    .build(),
            )
        }
        val manager = NotificationManagerCompat.from(c)
        // Older Android can keep the replaced one's time limit and take the new
        // one away with it.
        if (silent && timeout == 0L) manager.cancel(tag, ID)
        try {
            manager.notify(tag, ID, b.build())
        } catch (_: SecurityException) {
            // Permission was taken away.
        }
    }

    private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

    /** Extras do not tell PendingIntents apart; the data does. */
    private fun uri(tag: String, part: String) = Uri.Builder()
        .scheme("dhadda").authority("ask").appendPath(tag).appendPath(part).build()

    private fun open(c: Context, tag: String, part: String, job: String) = PendingIntent.getActivity(
        c,
        0,
        Intent(c, AskActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .setData(uri(tag, part))
            .putExtra(EXTRA_JOB, job),
        FLAGS,
    )

    fun cancel(c: Context, tag: String) = NotificationManagerCompat.from(c).cancel(tag, ID)

    private fun ours(c: Context) = if (Build.VERSION.SDK_INT >= 23) {
        c.getSystemService(NotificationManager::class.java).activeNotifications
            .filter { it.id == ID && it.tag != null && it.notification.extras.containsKey(EXTRA_ASKS) }
    } else {
        emptyList()
    }

    fun cancelAll(c: Context) = ours(c).forEach { cancel(c, it.tag) }

    fun shown(c: Context): List<Map<String, Any>> = ours(c).map {
        val extras = it.notification.extras
        mapOf(
            "tag" to it.tag,
            "asks" to extras.getBoolean(EXTRA_ASKS),
            "undo" to extras.getBoolean(EXTRA_UNDO),
        )
    }
}
