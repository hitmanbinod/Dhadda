package com.dhadda.expense

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.util.concurrent.Executors
import kotlin.math.abs

/**
 * What the payment listener keeps, in a private preferences file of its own:
 * the owner's yes, the apps switched on, the names of apps that sent a
 * notification, and the payments waiting to be checked in Dhadda.
 * Nothing of it is ever written to the log.
 */
object PaymentStore {
    private const val MAX_WAITING = 300
    private const val MAX_SEEN = 100
    private const val MAX_TEXT = 2000
    private const val MAX_LISTS = 20

    /** Posted again this soon with the same words, it is the same payment. */
    private const val REPEAT_MS = 10_000L
    private const val KEEP_MS = 90L * 24 * 3600 * 1000

    /**
     * Payment apps offered by name. Android shows only these to Dhadda, and
     * only because the manifest names each one: keep the two lists the same
     * (test/pay_apps_test.dart compares them).
     */
    val KNOWN = listOf(
        // Nepal
        "com.f1soft.esewa",
        "com.khalti",
        "com.swifttech.imepaymobile",
        "com.prabhutech.prabhupay",
        "com.f1soft.banksmart.siddhartha",
        // Many countries
        "com.google.android.apps.walletnfcrel",
        "com.samsung.android.spay",
        "com.paypal.android.p2pmobile",
        "com.revolut.revolut",
        "com.transferwise.android",
        // India
        "com.google.android.apps.nbu.paisa.user",
        "com.phonepe.app",
        "net.one97.paytm",
        "in.org.npci.upiapp",
        // Pakistan and Bangladesh
        "pk.com.telenor.phoenix",
        "com.techlogix.mobilinkcustomer",
        "com.bKash.customerapp",
        "com.konasl.nagad",
        // Europe
        "de.number26.android",
        "co.uk.getmondo",
        "com.starlingbank.android",
        "com.bunq.android",
        // United States
        "com.venmo",
        "com.squareup.cash",
        // Africa and China
        "com.safaricom.mpesa.lifestyle",
        "com.eg.android.AlipayGphone",
    )

    /**
     * The listener and the app use this one thread, off the UI thread, so what
     * the listener has handed over is stored before the app reads.
     */
    val io = Executors.newSingleThreadExecutor()

    private fun prefs(c: Context): SharedPreferences =
        c.applicationContext.getSharedPreferences("dhadda_payapps", Context.MODE_PRIVATE)

    fun agreed(c: Context) = prefs(c).getBoolean("agreed", false)

    @Synchronized
    fun agree(c: Context) {
        prefs(c).edit().putBoolean("agreed", true).commit()
    }

    fun chosen(c: Context): Set<String> =
        prefs(c).getStringSet("chosen", emptySet()).orEmpty().toSet()

    @Synchronized
    fun choose(c: Context, pkg: String, on: Boolean) {
        val set = chosen(c)
        prefs(c).edit().putStringSet("chosen", if (on) set + pkg else set - pkg).commit()
    }

    /** package -> name, oldest first. */
    fun seen(c: Context): Map<String, String> {
        val all = JSONArray(prefs(c).getString("seen", null) ?: return emptyMap())
        return (0 until all.length()).map { all.getJSONObject(it) }
            .associate { it.getString("package") to it.optString("label") }
    }

    @Synchronized
    fun remember(c: Context, pkg: String, label: String) {
        // Erased while this was on its way.
        if (!agreed(c)) return
        val all = seen(c).toMutableMap()
        // A later failed lookup must not erase a name found earlier.
        if (pkg in all && (label.isEmpty() || all[pkg] == label)) return
        all[pkg] = label
        val chosen = chosen(c)
        while (all.size > MAX_SEEN) {
            all.remove(all.keys.firstOrNull { it !in chosen && it != pkg } ?: break)
        }
        val out = JSONArray()
        all.forEach { (key, name) ->
            out.put(JSONObject().put("package", key).put("label", name))
        }
        prefs(c).edit().putString("seen", out.toString()).commit()
    }

    private fun read(c: Context): List<JSONObject> {
        val all = JSONArray(prefs(c).getString("waiting", null) ?: return emptyList())
        return (0 until all.length()).map { all.getJSONObject(it) }
    }

    private fun write(c: Context, items: List<JSONObject>) {
        val edit = prefs(c).edit()
        if (items.isEmpty()) {
            edit.remove("waiting")
        } else {
            edit.putString("waiting", JSONArray(items.takeLast(MAX_WAITING)).toString())
        }
        edit.commit()
    }

    /** Oldest first. What is over 90 days old is deleted on the way. */
    @Synchronized
    fun waiting(c: Context): List<JSONObject> {
        val all = read(c)
        val oldest = System.currentTimeMillis() - KEEP_MS
        val kept = all.filter { it.optLong("dateMs") >= oldest }
        if (kept.size < all.size) write(c, kept)
        return kept
    }

    private fun hash(s: String) = MessageDigest.getInstance("SHA-256")
        .digest(s.toByteArray())
        .joinToString("") { "%02x".format(it) }

    /**
     * The lines of a list that were not in it the last time it was posted. Two
     * alike are two payments. Only fingerprints are remembered.
     */
    @Synchronized
    fun newLines(c: Context, pkg: String, key: String, lines: List<String>): List<String> {
        if (!agreed(c) || pkg !in chosen(c)) return emptyList()
        val lists = JSONObject(prefs(c).getString("lists", null) ?: "{}")
        val name = hash(key)
        val before = lists.optJSONArray(name)
            ?.let { a -> MutableList(a.length()) { a.getString(it) } } ?: mutableListOf()
        val now = lines.map { hash("$pkg|$it") }
        val fresh = lines.filterIndexed { i, _ -> !before.remove(now[i]) }
        lists.remove(name)
        while (lists.length() >= MAX_LISTS) lists.remove(lists.keys().next())
        lists.put(name, JSONArray(now))
        prefs(c).edit().putString("lists", lists.toString()).commit()
        return fresh
    }

    @Synchronized
    fun forgetLines(c: Context, key: String) {
        val lists = JSONObject(prefs(c).getString("lists", null) ?: return)
        if (lists.remove(hash(key)) != null) {
            prefs(c).edit().putString("lists", lists.toString()).commit()
        }
    }

    /**
     * The same notification, met again after a reconnect, is kept once. With
     * [once], so is one posted again within [REPEAT_MS].
     */
    @Synchronized
    fun add(
        c: Context,
        pkg: String,
        label: String,
        title: String,
        text: String,
        at: Long,
        once: Boolean,
    ): Boolean {
        // Erased or switched off while this was on its way.
        if (!agreed(c) || pkg !in chosen(c)) return false
        val id = hash("$pkg|$title|$text|$at")
        val all = waiting(c)
        if (all.any {
                it.optString("id") == id ||
                    once && it.optString("package") == pkg &&
                    it.optString("title") == title.take(MAX_TEXT) &&
                    it.optString("text") == text.take(MAX_TEXT) &&
                    abs(it.optLong("dateMs") - at) < REPEAT_MS
            }
        ) {
            return false
        }
        write(
            c,
            all + JSONObject()
                .put("id", id)
                .put("package", pkg)
                .put("label", label)
                .put("title", title.take(MAX_TEXT))
                .put("text", text.take(MAX_TEXT))
                .put("dateMs", at),
        )
        return true
    }

    @Synchronized
    fun drop(c: Context, ids: Set<String>) = write(c, read(c).filter { it.optString("id") !in ids })

    @Synchronized
    fun clear(c: Context) {
        prefs(c).edit().clear().commit()
    }
}
