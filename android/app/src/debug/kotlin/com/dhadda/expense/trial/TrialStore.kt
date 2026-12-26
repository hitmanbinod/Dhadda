package com.dhadda.expense.trial

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Everything the trial keeps, in its own private preferences file.
 * Nothing here is ever written to logcat.
 */
object TrialStore {
    private const val MAX_EVENTS = 200
    private const val MAX_CAPTURED = 100
    private const val REPEAT_WINDOW_MS = 3L * 24 * 60 * 60 * 1000

    private fun prefs(c: Context): SharedPreferences =
        c.applicationContext.getSharedPreferences("dhadda_trial", Context.MODE_PRIVATE)

    fun time(at: Long): String =
        if (at == 0L) "never" else SimpleDateFormat("d MMM, HH:mm:ss", Locale.ENGLISH).format(Date(at))

    @Synchronized fun agreed(c: Context) = prefs(c).getBoolean("agreed", false)

    @Synchronized fun agree(c: Context) = prefs(c).edit().putBoolean("agreed", true).apply()

    @Synchronized fun chosen(c: Context): Set<String> =
        HashSet(prefs(c).getStringSet("chosen", emptySet()) ?: emptySet())

    @Synchronized fun choose(c: Context, pkg: String, on: Boolean) {
        val set = HashSet(chosen(c))
        if (on) set.add(pkg) else set.remove(pkg)
        prefs(c).edit().putStringSet("chosen", set).apply()
    }

    /** package -> {label, source} */
    @Synchronized fun seen(c: Context) = JSONObject(prefs(c).getString("seen", "{}")!!)

    @Synchronized fun remember(c: Context, pkg: String, label: String, source: String) {
        val all = seen(c)
        val old = all.optJSONObject(pkg)
        // A later failed lookup must not erase a name found earlier.
        if (old != null && label.isEmpty() && old.optString("label").isNotEmpty()) return
        all.put(pkg, JSONObject().put("label", label).put("source", source))
        prefs(c).edit().putString("seen", all.toString()).apply()
    }

    @Synchronized fun countOther(c: Context) {
        val p = prefs(c)
        p.edit().putInt("otherCount", p.getInt("otherCount", 0) + 1)
            .putLong("otherLast", System.currentTimeMillis()).apply()
    }

    @Synchronized fun otherCount(c: Context) = prefs(c).getInt("otherCount", 0)

    @Synchronized fun otherLast(c: Context) = prefs(c).getLong("otherLast", 0L)

    @Synchronized fun touch(c: Context) =
        prefs(c).edit().putLong("lastSeen", System.currentTimeMillis()).apply()

    @Synchronized fun lastSeen(c: Context) = prefs(c).getLong("lastSeen", 0L)

    private fun list(c: Context, name: String): MutableList<JSONObject> {
        val array = JSONArray(prefs(c).getString(name, "[]")!!)
        return MutableList(array.length()) { array.getJSONObject(it) }
    }

    private fun save(c: Context, name: String, items: List<JSONObject>, max: Int) =
        prefs(c).edit().putString(name, JSONArray(items.takeLast(max)).toString()).apply()

    /** Oldest first. */
    @Synchronized fun events(c: Context): List<JSONObject> = list(c, "events")

    @Synchronized fun log(c: Context, text: String) {
        val item = JSONObject().put("at", System.currentTimeMillis()).put("text", text)
        save(c, "events", list(c, "events") + item, MAX_EVENTS)
    }

    /** Oldest first. */
    @Synchronized fun captured(c: Context): List<JSONObject> = list(c, "captured")

    /** Stores a notification, or counts it as a repeat of one already stored. */
    @Synchronized fun capture(c: Context, item: JSONObject) {
        val items = list(c, "captured")
        val old = items.lastOrNull { o ->
            listOf("key", "title", "text").all { o.optString(it) == item.optString(it) } &&
                item.getLong("received") - o.getLong("received") < REPEAT_WINDOW_MS
        }
        if (old != null) {
            old.put("repeats", old.optInt("repeats") + 1)
            // A new post time may be a second, equal payment, not a repeat.
            val at = item.getLong("posted")
            val times = old.optJSONArray("postedAgain") ?: JSONArray()
            val known = (0 until times.length()).any { times.getLong(it) == at }
            if (at != old.getLong("posted") && !known) old.put("postedAgain", times.put(at))
        } else {
            items.add(item)
        }
        save(c, "captured", items, MAX_CAPTURED)
    }

    @Synchronized fun clear(c: Context) = prefs(c).edit().clear().apply()
}
