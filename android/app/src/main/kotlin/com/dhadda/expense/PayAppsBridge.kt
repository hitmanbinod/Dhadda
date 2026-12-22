package com.dhadda.expense

import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.core.app.NotificationCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

private const val CHANNEL_ID = "bill_details"
private const val TAG = "bill_details"
private const val EXTRA_LABEL = "label"
private const val EXTRA_VALUE = "value"

/**
 * The payment app of a bill: lists and opens launchable apps (nothing is sent
 * to them) and shows the bill's numbers in a quiet notification with copy
 * actions.
 */
class PayAppsBridge(private val context: Context) {

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "list" -> result.success(list())
                "label" -> result.success(label(call.argument<String>("package") ?: ""))
                "open" -> result.success(open(call.argument<String>("package") ?: ""))
                "showDetails" -> {
                    showDetails(
                        call.argument<String>("billId") ?: "",
                        call.argument<String>("title") ?: "",
                        call.argument<List<String>>("lines") ?: emptyList(),
                        call.argument<List<Map<String, String>>>("copies") ?: emptyList(),
                    )
                    result.success(null)
                }
                "cancelDetails" -> {
                    manager().cancel(TAG, (call.argument<String>("billId") ?: "").hashCode())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("PAY_APPS", "$e", null)
        }
    }

    private fun list(): List<Map<String, String>> {
        val pm = context.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(launcher, 0)
            .filter { it.activityInfo.packageName != context.packageName }
            .distinctBy { it.activityInfo.packageName }
            .map {
                mapOf(
                    "package" to it.activityInfo.packageName,
                    "label" to it.activityInfo.applicationInfo.loadLabel(pm).toString(),
                )
            }
    }

    /** Null when the package has nothing to open on this phone. */
    private fun label(pkg: String): String? {
        val pm = context.packageManager
        if (pm.getLaunchIntentForPackage(pkg) == null) return null
        return try {
            pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
    }

    private fun open(pkg: String): Boolean {
        val intent = context.packageManager.getLaunchIntentForPackage(pkg) ?: return false
        return try {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun manager() =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun showDetails(
        billId: String,
        title: String,
        lines: List<String>,
        copies: List<Map<String, String>>,
    ) {
        val manager = manager()
        // Without permission it is simply left out; nothing is asked here.
        if (!manager.areNotificationsEnabled()) return
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            // LOW: no sound and no pop-up.
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "Bill details",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply { description = "Your numbers, while you pay a bill" },
            )
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        // The lock screen shows that there are details, never the numbers.
        val hidden = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_bill)
            .setContentTitle("Bill details")
            .build()
        val builder = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_bill)
            .setContentTitle(title)
            .setContentText(lines.joinToString(", "))
            .setStyle(NotificationCompat.BigTextStyle().bigText(lines.joinToString("\n")))
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPublicVersion(hidden)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .setOnlyAlertOnce(true)
        context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
            builder.setContentIntent(PendingIntent.getActivity(context, 0, it, flags))
        }
        copies.take(2).forEachIndexed { i, copy ->
            val label = copy["label"] ?: return@forEachIndexed
            val intent = Intent(context, BillDetailCopyActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                // Makes each action its own PendingIntent.
                .setData(Uri.parse("dhadda-copy://${Uri.encode(billId)}/$i"))
                .putExtra(EXTRA_LABEL, label)
                .putExtra(EXTRA_VALUE, copy["value"] ?: "")
            builder.addAction(0, label, PendingIntent.getActivity(context, 0, intent, flags))
        }
        manager.notify(TAG, billId.hashCode(), builder.build())
    }
}

/**
 * A notification's copy action: puts one bill detail on the clipboard. It has
 * to be an activity, shown for a moment and see-through: phones such as
 * HyperOS ignore a clipboard write made from the background, which is where a
 * receiver runs while the payment app is in front.
 */
class BillDetailCopyActivity : Activity() {
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus || isFinishing) return
        intent.getStringExtra(EXTRA_VALUE)?.let {
            val clipboard =
                getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            clipboard.setPrimaryClip(
                ClipData.newPlainText(intent.getStringExtra(EXTRA_LABEL) ?: "Bill detail", it),
            )
        }
        finish()
    }
}
