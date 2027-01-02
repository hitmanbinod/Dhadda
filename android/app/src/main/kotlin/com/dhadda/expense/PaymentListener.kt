package com.dhadda.expense

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject

/**
 * Keeps the notifications of the payment apps the owner switched on until
 * Dhadda is opened. Android hands over every app's: of the others only the
 * name is noted, and before the owner has agreed nothing at all.
 */
class PaymentListener : NotificationListenerService() {
    companion object {
        @Volatile
        var connected = false
            private set

        /** Told on the UI thread when [connected] changes. */
        var onChange: (() -> Unit)? = null

        private val main = Handler(Looper.getMainLooper())
        private const val ASK_WITHIN_MS = 6 * 3600 * 1000L
        private val number = Regex("""\d+""")

        @Volatile
        private var live: PaymentListener? = null

        /** An app was just switched on: what it still shows counts too. */
        fun readShowing(pkg: String) {
            live?.run { guard { activeNotifications?.forEach { if (it.packageName == pkg) guard { handle(it) } } } }
        }

        fun component(c: Context) = ComponentName(c, PaymentListener::class.java)
    }

    override fun onListenerConnected() {
        live = this
        guard {
            // What came while the phone had it stopped is often still there.
            if (PaymentStore.agreed(this)) activeNotifications?.forEach { guard { handle(it) } }
        }
        // Last, so whoever waits for it also finds what was just handed over.
        set(true)
    }

    override fun onListenerDisconnected() {
        live = null
        set(false)
        guard { requestRebind(component(this)) }
    }

    override fun onDestroy() {
        live = null
        set(false)
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        guard { if (sbn != null) handle(sbn) }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        // Its next list starts afresh.
        val key = sbn?.key ?: return
        PaymentStore.io.execute { guard { PaymentStore.forgetLines(this, key) } }
    }

    private fun set(value: Boolean) {
        if (connected == value) return
        connected = value
        main.post { onChange?.invoke() }
    }

    /** Nothing is logged: an error's message could carry notification text. */
    private inline fun guard(block: () -> Unit) {
        try {
            block()
        } catch (_: Exception) {
        }
    }

    private fun handle(sbn: StatusBarNotification) {
        val pkg = sbn.packageName
        if (pkg == packageName || !PaymentStore.agreed(this)) return
        val read = pkg in PaymentStore.chosen(this)
        PaymentStore.io.execute {
            guard {
                val label = nameOf(sbn)
                PaymentStore.remember(this, pkg, label)
                if (read) keep(sbn, label)
            }
        }
    }

    private fun nameOf(sbn: StatusBarNotification): String {
        val pm = packageManager
        PaymentApps.label(this, sbn.packageName)?.let { return it }
        // An app Android hides from Dhadda: its notification names it.
        @Suppress("DEPRECATION")
        val info = sbn.notification.extras?.getParcelable<ApplicationInfo>("android.appInfo")
        // loadLabel gives back the package name when it finds nothing.
        return info?.loadLabel(pm)?.toString()?.takeIf { it != sbn.packageName }.orEmpty()
    }

    private fun keep(sbn: StatusBarNotification, label: String) {
        val n = sbn.notification
        // A summary repeats its children. One that stays up is progress of some
        // kind, except from a payment app, which may say "paid" that way.
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (n.flags and Notification.FLAG_ONGOING_EVENT != 0 &&
            sbn.packageName !in PaymentStore.KNOWN
        ) {
            return
        }
        fun extra(name: String) = n.extras?.getCharSequence(name)?.toString().orEmpty()
        val title = extra(Notification.EXTRA_TITLE)
        val short = extra(Notification.EXTRA_TEXT)
        val long = extra(Notification.EXTRA_BIG_TEXT)
        val text = if (long.contains(short) || short.none { it.isDigit() } && long.isNotEmpty()) {
            long
        } else {
            short
        }
        val name = label.ifEmpty { PaymentStore.seen(this)[sbn.packageName].orEmpty() }
            .ifEmpty { sbn.packageName }
        // "3 new messages" and a list: what they say is in the list, one message
        // a line. No digit, no amount.
        val lines = n.extras?.getCharSequenceArray(Notification.EXTRA_TEXT_LINES).orEmpty()
            .mapNotNull { line -> line?.toString()?.takeIf { s -> s.any { it.isDigit() } } }
        fun add(heading: String, said: String, line: Int? = null) {
            // Lines posted together still need an id each.
            val at = sbn.postTime + (line ?: 0)
            val new = PaymentStore.add(
                this,
                sbn.packageName,
                name,
                heading,
                said,
                at,
                once = line == null,
            )
            // "Ask right away", but not about what was met again hours later.
            if (new && AskWorker.on(this) && System.currentTimeMillis() - at < ASK_WITHIN_MS) {
                AskWorker.submit(this, JSONObject().put("do", "arrived").put("date", at))
            }
        }
        fun numbers(s: String) = number.findAll(s).map { it.value }.toList()
        val own = numbers(text).ifEmpty { numbers(title) }
        // Nothing to add when a line has the same numbers. This also skips text
        // Android has hidden.
        if (own.isNotEmpty() && lines.none { numbers(it).containsAll(own) }) add(title, text)
        if (lines.isEmpty()) return
        // A count in the heading must not be taken for an amount.
        val heading = if (title.any { it.isDigit() }) "" else title
        PaymentStore.newLines(this, sbn.packageName, sbn.key, lines)
            .forEachIndexed { i, it -> add(heading, it, i) }
    }
}
