package com.dhadda.expense

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.service.notification.NotificationListenerService
import androidx.core.app.NotificationManagerCompat
import androidx.core.graphics.drawable.toBitmap
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/** Looks up an app the phone lets Dhadda see. */
object PaymentApps {
    private const val ICON_PX = 96

    /** Null when it is not installed, or hidden from Dhadda. */
    fun label(c: Context, pkg: String): String? = try {
        val pm = c.packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    /**
     * Every app that can be opened, by name. Asked for only while the owner
     * picks one; the answer goes to that page and is not kept.
     */
    fun installed(c: Context): List<Map<String, String>> {
        val pm = c.packageManager
        val open = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(open, 0)
            .map { it.activityInfo.applicationInfo }
            .distinctBy { it.packageName }
            .filter { it.packageName != c.packageName }
            .map { mapOf("package" to it.packageName, "label" to it.loadLabel(pm).toString()) }
    }

    fun icon(c: Context, pkg: String): ByteArray? = try {
        ByteArrayOutputStream().use { out ->
            c.packageManager.getApplicationIcon(pkg).toBitmap(ICON_PX, ICON_PX)
                .compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        }
    } catch (_: Exception) {
        null
    }
}

/** Channel "expense/payapps"; the Dart side is lib/sync/pay_apps.dart. */
class PaymentAppsBridge(private val context: Context, private val channel: MethodChannel) :
    MethodChannel.MethodCallHandler {

    private companion object {
        const val WAIT_MS = 1500L
        const val STEP_MS = 100L
        val main = Handler(Looper.getMainLooper())
    }

    private val changed: () -> Unit = { channel.invokeMethod("changed", null) }

    fun attach() {
        channel.setMethodCallHandler(this)
        // The screens are told; the headless engine has none.
        if (context is Activity) PaymentListener.onChange = changed
    }

    fun detach() {
        // The next activity may have taken over already.
        if (PaymentListener.onChange === changed) PaymentListener.onChange = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val app = context.applicationContext
        when (call.method) {
            "status" -> answer(result) { status(app) }
            "agree" -> answer(result) { PaymentStore.agree(app); null }
            "apps" -> answer(result) { apps(app) }
            "installed" -> answer(result) { PaymentApps.installed(app) }
            "icon" -> {
                val pkg = call.argument<String>("package").orEmpty()
                answer(result) { PaymentApps.icon(app, pkg) }
            }
            "choose" -> {
                val pkg = call.argument<String>("package").orEmpty()
                val on = call.argument<Boolean>("on") == true
                answer(result) {
                    if (pkg.isNotEmpty()) PaymentStore.choose(app, pkg, on)
                    if (on) PaymentListener.readShowing(pkg)
                    null
                }
            }
            "waiting" -> answer(result) {
                PaymentStore.waiting(app).map { n -> n.keys().asSequence().associateWith { n.get(it) } }
            }
            "drop" -> {
                val ids = call.argument<List<String>>("ids").orEmpty().toSet()
                answer(result) { PaymentStore.drop(app, ids); null }
            }
            "clear" -> answer(result) { PaymentStore.clear(app); null }
            "reconnect" -> reconnect(result)
            "openAccess" -> result.success(openAccess())
            "openAppInfo" -> result.success(openAppInfo())
            "openAutostart" -> result.success(openAutostart())
            else -> result.notImplemented()
        }
    }

    /** Works off the UI thread and answers on it. */
    private fun answer(result: MethodChannel.Result, work: () -> Any?) {
        PaymentStore.io.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                // The kind only: a message could carry notification text.
                main.post { result.error("PAYAPPS", e.javaClass.simpleName, null) }
            }
        }
    }

    private fun status(c: Context): Map<String, Any> {
        // Deletes what is too old, also while nothing is being read.
        PaymentStore.waiting(c)
        return mapOf(
            "agreed" to PaymentStore.agreed(c),
            "allowed" to (c.packageName in NotificationManagerCompat.getEnabledListenerPackages(c)),
            "connected" to PaymentListener.connected,
            "lockable" to lockable(c),
            "autostart" to autostart(c),
            "chosen" to PaymentStore.chosen(c).size,
        )
    }

    /** From Android 13 the switch can be locked, but not for a store's copy. */
    private fun lockable(c: Context): Boolean {
        if (Build.VERSION.SDK_INT < 33) return false
        return try {
            c.packageManager.getInstallSourceInfo(c.packageName).packageSource !=
                PackageInstaller.PACKAGE_SOURCE_STORE
        } catch (_: Exception) {
            true
        }
    }

    private val xiaomi: Boolean
        get() = listOf(Build.MANUFACTURER, Build.BRAND).any {
            it.lowercase() in setOf("xiaomi", "redmi", "poco")
        }

    /** Xiaomi's own setting. Without it, an app swiped away stays closed. */
    private fun autostart(c: Context): String {
        if (!xiaomi) return "none"
        return try {
            val state = Class.forName("android.miui.AppOpsUtils")
                .getMethod("getApplicationAutoStart", Context::class.java, String::class.java)
                .invoke(null, c, c.packageName)
            when (state) {
                0 -> "on"
                1 -> "off"
                else -> "unknown"
            }
        } catch (_: Throwable) {
            "unknown"
        }
    }

    private fun apps(c: Context): List<Map<String, Any?>> {
        val seen = PaymentStore.seen(c)
        val chosen = PaymentStore.chosen(c)
        fun row(pkg: String, known: Boolean): Map<String, Any?>? {
            val label = PaymentApps.label(c, pkg)
            if (known && label == null && pkg !in chosen) return null
            return mapOf(
                "package" to pkg,
                "label" to (label ?: seen[pkg]?.ifEmpty { null } ?: pkg),
                "icon" to if (label == null) null else PaymentApps.icon(c, pkg),
                "known" to known,
                "chosen" to (pkg in chosen),
                "seen" to (pkg in seen),
            )
        }
        val others = (seen.keys + chosen - PaymentStore.KNOWN.toSet())
            .mapNotNull { row(it, false) }
            .sortedBy { (it["label"] as String).lowercase() }
        return PaymentStore.KNOWN.mapNotNull { row(it, true) } + others
    }

    /**
     * Asks Android to connect the listener again and waits a moment for it.
     * Never by switching the component off and on: newer versions then take
     * the access away.
     */
    private fun reconnect(result: MethodChannel.Result) {
        if (!PaymentListener.connected) {
            try {
                NotificationListenerService.requestRebind(PaymentListener.component(context))
            } catch (_: Exception) {
            }
        }
        val end = SystemClock.uptimeMillis() + WAIT_MS
        fun look() {
            when {
                PaymentListener.connected -> result.success(true)
                SystemClock.uptimeMillis() >= end -> result.success(false)
                else -> main.postDelayed(::look, STEP_MS)
            }
        }
        look()
    }

    private fun open(intent: Intent): Boolean = try {
        (context as? Activity)?.startActivity(intent) != null
    } catch (_: Exception) {
        false
    }

    private fun openAccess(): Boolean {
        if (Build.VERSION.SDK_INT >= 30) {
            val own = PaymentListener.component(context).flattenToString()
            val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, own)
            if (open(detail)) return true
        }
        return open(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
    }

    private fun openAppInfo() = open(
        Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", context.packageName, null),
        ),
    )

    private fun openAutostart() = open(
        Intent().setComponent(
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            ),
        ),
    ) || openAppInfo()
}
