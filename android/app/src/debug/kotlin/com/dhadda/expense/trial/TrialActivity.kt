package com.dhadda.expense.trial

import android.app.Activity
import android.app.AlertDialog
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView
import android.widget.Toast
import androidx.core.app.NotificationManagerCompat
import org.json.JSONObject

class TrialActivity : Activity() {
    private val paymentApps = listOf(
        "com.f1soft.esewa", "com.khalti", "com.prabhutech.prabhupay",
        "com.swifttech.imepaymobile", "com.f1soft.banksmart.siddhartha",
        "com.google.android.apps.walletnfcrel", "com.google.android.apps.nbu.paisa.user",
        "com.phonepe.app", "com.paypal.android.p2pmobile", "com.revolut.revolut",
    )
    private lateinit var page: LinearLayout

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        page = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val edge = (20 * resources.displayMetrics.density).toInt()
        page.setPadding(edge, edge, edge, edge)
        val scroll = ScrollView(this).apply { addView(page) }
        // The page draws edge to edge, so keep it clear of the system bars.
        scroll.setOnApplyWindowInsetsListener { view, insets ->
            if (Build.VERSION.SDK_INT >= 30) {
                val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            } else {
                @Suppress("DEPRECATION")
                view.setPadding(
                    insets.systemWindowInsetLeft, insets.systemWindowInsetTop,
                    insets.systemWindowInsetRight, insets.systemWindowInsetBottom,
                )
            }
            insets
        }
        setContentView(scroll)
        if (Build.VERSION.SDK_INT >= 30) {
            // Dark status and navigation icons on the light page.
            val light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or
                WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            window.insetsController?.setSystemBarsAppearance(light, light)
        }
    }

    override fun onResume() {
        super.onResume()
        build()
    }

    private fun build() {
        page.removeAllViews()
        heading("Dhadda Trial")
        if (!TrialStore.agreed(this)) {
            line(
                "This trial checks if Dhadda can read payment notifications. It reads only the apps " +
                    "you switch on. For other apps it notes the app's name and nothing they say. " +
                    "Everything stays on this phone, inside Dhadda Dev, until you delete it.",
            )
            button("Continue") {
                TrialStore.agree(this)
                build()
            }
            return
        }
        button("Refresh") { build() }
        status()
        apps()
        payments()
        connection()
        button("Delete all trial data") {
            AlertDialog.Builder(this)
                .setTitle("Delete all trial data?")
                .setMessage("This cannot be undone. Notification access stays on until you turn it off in Settings.")
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Delete") { _, _ ->
                    TrialStore.clear(this)
                    build()
                }
                .show()
        }
    }

    private fun status() {
        heading("Status")
        val allowed = packageName in NotificationManagerCompat.getEnabledListenerPackages(this)
        line("Notification access: " + if (allowed) "allowed" else "not allowed")
        val since = TrialListener.connectedSince
        line("Listening now: " + if (since > 0) "yes, since " + TrialStore.time(since) else "no")
        button("Allow notification access") { openAccess() }
        button("App info") {
            open(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
        }
        small("If the switch is greyed out: App info, the three dots, Allow restricted settings.")
    }

    private fun open(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (e: Exception) {
        false
    }

    private fun openAccess() {
        if (Build.VERSION.SDK_INT >= 30) {
            val own = ComponentName(this, TrialListener::class.java).flattenToString()
            val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, own)
            if (open(detail)) return
        }
        open(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
    }

    private fun label(pkg: String): String? = try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
    } catch (e: PackageManager.NameNotFoundException) {
        null
    }

    private fun apps() {
        val chosen = TrialStore.chosen(this)
        heading("Payment apps on this phone")
        val installed = paymentApps.filter { label(it) != null }
        if (installed.isEmpty()) line("None found.")
        installed.forEach { toggle(it, label(it)!!, it in chosen) }

        heading("Other apps that sent a notification")
        val seen = TrialStore.seen(this)
        val others = seen.keys().asSequence().filter { it !in installed }.sorted().toList()
        if (others.isEmpty()) line("None yet.")
        others.forEach { pkg ->
            val info = seen.getJSONObject(pkg)
            toggle(pkg, info.optString("label").ifEmpty { pkg }, pkg in chosen)
            small("$pkg\nName: " + info.optString("source"))
        }
    }

    private fun appName(pkg: String): String =
        label(pkg) ?: TrialStore.seen(this).optJSONObject(pkg)?.optString("label")?.ifEmpty { null } ?: pkg

    private fun flags(item: JSONObject): String = listOfNotNull(
        "group summary".takeIf { item.optBoolean("summary") },
        "ongoing".takeIf { item.optBoolean("ongoing") },
        "text hidden by Android".takeIf { item.optBoolean("hidden") },
        item.optInt("repeats").takeIf { it > 0 }?.let { "repeated $it times" },
        item.optJSONArray("postedAgain")?.let { times ->
            "posted again at " + (0 until times.length()).joinToString(" and ") {
                TrialStore.time(times.getLong(it)).substringAfter(", ")
            }
        },
    ).joinToString(", ").ifEmpty { "none" }

    /** What "Copy" puts on the clipboard for one notification. */
    private fun covered(item: JSONObject): String {
        val at = TrialStore.time(item.getLong("posted")).substringAfter(", ")
        val words = listOf("title", "text", "bigText", "subText")
            .filter { item.optString(it).isNotEmpty() }
            .joinToString("\n") { "$it: " + TrialCover.cover(item.optString(it)) }
        return "${item.optString("package")} at $at\ncategory: ${item.optString("category")}, " +
            "channel: ${item.optString("channel")}, flags: ${flags(item)}\n$words"
    }

    private fun payments() {
        heading("Payments seen")
        val items = TrialStore.captured(this).asReversed()
        if (items.isEmpty()) {
            line("Nothing yet.")
            return
        }
        button("Copy with names and numbers covered") {
            val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            val all = items.joinToString("\n\n") { covered(it) }
            clipboard.setPrimaryClip(ClipData.newPlainText("Dhadda Trial", all))
            Toast.makeText(this, "Copied", Toast.LENGTH_SHORT).show()
        }
        items.forEach { item ->
            bold(appName(item.optString("package")) + " · " + TrialStore.time(item.getLong("posted")))
            listOf("title", "text", "bigText", "subText")
                .map { item.optString(it) }
                .filter { it.isNotEmpty() }
                .forEach { line(it) }
            small("Flags: " + flags(item))
            small("Copied as:\n" + covered(item))
        }
    }

    private fun connection() {
        heading("Connection")
        line(
            "Other apps' notifications: ${TrialStore.otherCount(this)}, last " +
                TrialStore.time(TrialStore.otherLast(this)),
        )
        TrialStore.events(this).asReversed().forEach {
            small(TrialStore.time(it.getLong("at")) + "  " + it.optString("text"))
        }
    }

    private fun add(view: View) = page.addView(view)

    private fun text(value: String, size: Float, style: Int = Typeface.NORMAL) {
        add(TextView(this).apply {
            text = value
            textSize = size
            setTypeface(typeface, style)
            setPadding(0, 8, 0, 8)
        })
    }

    private fun heading(value: String) = text(value, 20f, Typeface.BOLD)

    private fun bold(value: String) = text(value, 16f, Typeface.BOLD)

    private fun line(value: String) = text(value, 16f)

    private fun small(value: String) = text(value, 13f)

    private fun button(value: String, action: () -> Unit) {
        add(Button(this).apply {
            text = value
            isAllCaps = false
            setOnClickListener { action() }
        })
    }

    private fun toggle(pkg: String, name: String, on: Boolean) {
        add(Switch(this).apply {
            text = name
            textSize = 16f
            isChecked = on
            minHeight = (48 * resources.displayMetrics.density).toInt()
            setOnCheckedChangeListener { _, checked -> TrialStore.choose(context, pkg, checked) }
        })
    }
}
