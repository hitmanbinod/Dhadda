package com.dhadda.expense.trial

import android.app.Notification
import android.content.ComponentName
import android.content.pm.ApplicationInfo
import android.content.res.Resources
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject

class TrialListener : NotificationListenerService() {
    companion object {
        /** 0 while not connected. */
        @Volatile var connectedSince = 0L
            private set
        private var firstConnectInProcess = true
    }

    override fun onListenerConnected() = guard {
        connectedSince = System.currentTimeMillis()
        val restarted = firstConnectInProcess
        firstConnectInProcess = false
        if (!TrialStore.agreed(this)) return@guard
        TrialStore.log(
            this,
            "Connected" + (if (restarted) " after a restart of the app" else "") +
                ". Last notification seen: " + TrialStore.time(TrialStore.lastSeen(this)),
        )
        val active = try {
            activeNotifications
        } catch (e: SecurityException) {
            null
        }
        active?.forEach { sbn -> guard { handle(sbn, catchingUp = true) } }
    }

    override fun onListenerDisconnected() = guard {
        connectedSince = 0L
        if (TrialStore.agreed(this)) TrialStore.log(this, "Disconnected")
        requestRebind(ComponentName(this, TrialListener::class.java))
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) = guard {
        if (sbn != null) handle(sbn, catchingUp = false)
    }

    private fun guard(block: () -> Unit) {
        try {
            block()
        } catch (e: Exception) {
            // The class name only: a message could carry notification text.
            try {
                if (TrialStore.agreed(this)) TrialStore.log(this, "Error: " + e.javaClass.simpleName)
            } catch (ignored: Exception) {
            }
        }
    }

    private fun handle(sbn: StatusBarNotification, catchingUp: Boolean) {
        val pkg = sbn.packageName
        if (pkg == packageName || !TrialStore.agreed(this)) return
        val chosen = pkg in TrialStore.chosen(this)
        if (!catchingUp) TrialStore.touch(this)
        if (!chosen) {
            // Not switched on: the app's name only, never what it says.
            rememberName(sbn)
            // What is still in the panel was counted when it arrived.
            if (!catchingUp) TrialStore.countOther(this)
            return
        }
        capture(sbn)
    }

    private fun rememberName(sbn: StatusBarNotification) {
        val pkg = sbn.packageName
        var label = ""
        var source = "no name"
        try {
            label = packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
            source = "package manager"
        } catch (e: Exception) {
            @Suppress("DEPRECATION")
            val info = sbn.notification.extras?.getParcelable<ApplicationInfo>("android.appInfo")
            if (info != null) {
                label = info.loadLabel(packageManager).toString()
                // loadLabel gives back the package name when it finds nothing.
                if (label == pkg) label = "" else source = "from the notification"
            }
        }
        TrialStore.remember(this, pkg, label, source)
    }

    private fun capture(sbn: StatusBarNotification) {
        rememberName(sbn)
        val n = sbn.notification
        fun extra(name: String) = n.extras?.getCharSequence(name)?.toString() ?: ""
        val title = extra(Notification.EXTRA_TITLE)
        val text = extra(Notification.EXTRA_TEXT)
        val big = extra(Notification.EXTRA_BIG_TEXT)
        TrialStore.capture(
            this,
            JSONObject()
                .put("key", sbn.key)
                .put("package", sbn.packageName)
                .put("title", title)
                .put("text", text)
                .put("bigText", if (big == text) "" else big)
                .put("subText", extra(Notification.EXTRA_SUB_TEXT))
                .put("posted", sbn.postTime)
                .put("received", System.currentTimeMillis())
                .put("category", n.category ?: "")
                .put("channel", if (Build.VERSION.SDK_INT >= 26) n.channelId ?: "" else "")
                .put("summary", n.flags and Notification.FLAG_GROUP_SUMMARY != 0)
                .put("ongoing", n.flags and Notification.FLAG_ONGOING_EVENT != 0)
                .put("hidden", isHidden(text) || isHidden(big)),
        )
    }

    /** Android 15 swaps sensitive text for a fixed system sentence. */
    private fun isHidden(text: String): Boolean {
        if (text.isEmpty()) return false
        val system = Resources.getSystem()
        val id = system.getIdentifier("redacted_notification_message", "string", "android")
        val hidden = if (id != 0) system.getString(id) else "Sensitive notification content hidden"
        return text == hidden
    }
}
