package com.dhadda.expense

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import org.json.JSONObject
import java.io.File
import java.text.NumberFormat
import java.util.Calendar
import java.util.Locale

private val widgetWholeFormat: NumberFormat = NumberFormat.getNumberInstance(Locale.getDefault()).apply {
    minimumFractionDigits = 0
    maximumFractionDigits = 0
}
private val widgetPaisaFormat: NumberFormat = NumberFormat.getNumberInstance(Locale.getDefault()).apply {
    minimumFractionDigits = 2
    maximumFractionDigits = 2
}

/**
 * The grouped number, same rule as the app's money(): whole amounts have no
 * decimals (900), every other amount exactly two (99.50), decided on the value
 * rounded to the paisa. Sign is the caller's job, so zero never shows "-0".
 */
fun widgetNumber(value: Double): String {
    val cents = Math.round(Math.abs(value) * 100.0 + 1e-6)
    return if (cents % 100L == 0L) widgetWholeFormat.format(cents / 100L)
    else widgetPaisaFormat.format(cents / 100.0)
}

/**
 * What the home-screen widgets show. Everything is read directly from the
 * app's own private SQLite file and Flutter SharedPreferences with platform
 * APIs only — no plugin, no network, no new dependency.
 *
 * While the app's Hide amounts is on, or a PIN lock is and Security > Hide in
 * widgets was not turned off, the numeric values are masked. The widget never unlocks anything: tapping it
 * only opens the app, which shows the lock gate.
 */
data class WidgetCategory(val name: String, val amount: Double)

data class WidgetEntry(val kind: String, val title: String, val meta: String, val amount: Double)

/** One person's outstanding balance. direction: "in" = owes you, "out" = you owe. */
data class WidgetPerson(val name: String, val amount: Double, val direction: String)

data class WidgetData(
    val hidden: Boolean,
    val symbol: String,
    val todaySpend: Double,
    val monthSpend: Double,
    val monthIncome: Double,
    val toReceive: Double,
    val toReturn: Double,
    val monthLabel: String = "This month",
    val todayLabel: String = "Today",
    val topCategories: List<WidgetCategory> = emptyList(),
    val recent: List<WidgetEntry> = emptyList(),
    val people: List<WidgetPerson> = emptyList(),
    val weekTotal: Double = 0.0,
    val weekValues: List<Int> = emptyList(),
    val weekToday: Int = -1,
    val weekLabels: List<String> = emptyList(),
) {
    /** Grouped currency, e.g. "रू 2,000". */
    fun amount(value: Double): String =
        if (hidden) "••••"
        else "$symbol ${widgetNumber(value)}"

    /** Net balance keeps the sign before the symbol: "-रू 2,000". */
    fun signedAmount(value: Double): String {
        if (hidden) return "••••"
        val sign = if (Math.round(value * 100.0) < 0L) "-" else ""
        return "$sign$symbol " +
            widgetNumber(value)
    }

    /** Net balance with an explicit sign, e.g. "+रू 1,200". */
    fun netAmount(value: Double): String {
        if (hidden) return "••••"
        val sign = if (Math.round(value * 100.0) < 0L) "-" else "+"
        return "$sign$symbol " + widgetNumber(value)
    }
}

object WidgetSnapshot {
    private const val PREFS = "FlutterSharedPreferences"
    private const val PIN_KEY = "flutter.expense_pin_hash_v1"
    /** Security > Hide in widgets; on unless turned off. */
    private const val HIDE_KEY = "flutter.expense_widget_hide_v1"
    private const val META_KEY = "flutter.expense_meta_v1"
    private const val SNAPSHOT_KEY = "flutter.widget_calendar_snapshot_v1"

    // Mirrors ExpenseStore.currencySymbols; never hard-coded in the layouts.
    private val symbols = mapOf(
        "NPR" to "रू",
        "INR" to "₹",
        "USD" to "$",
        "EUR" to "€",
        "GBP" to "£",
        "AUD" to "A$",
        "CAD" to "C$",
        "AED" to "AED",
        "JPY" to "¥",
        "CNY" to "¥",
    )

    private fun midnight(vararg drop: Int): Long {
        val c = Calendar.getInstance()
        c.set(Calendar.HOUR_OF_DAY, 0)
        c.set(Calendar.MINUTE, 0)
        c.set(Calendar.SECOND, 0)
        c.set(Calendar.MILLISECOND, 0)
        for (field in drop) c.add(field, 1)
        return c.timeInMillis
    }

    fun load(context: Context): WidgetData {
        var hidden = false
        var symbol = "रू"
        var today = 0.0
        var spent = 0.0
        var income = 0.0
        var receive = 0.0
        var ret = 0.0
        var monthLabel = "This month"
        var todayLabel = "Today"
        var snapMonthStart = -1L
        var snapMonthEnd = -1L
        var snapDayStart = -1L
        var snapDayEnd = -1L
        val topCategories = ArrayList<WidgetCategory>()
        val recent = ArrayList<WidgetEntry>()
        val people = ArrayList<WidgetPerson>()
        var weekTotal = 0.0
        var weekToday = -1
        val weekValues = IntArray(7)
        val weekLabels = ArrayList<String>(7)

        try {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            hidden = !prefs.getString(PIN_KEY, "").isNullOrEmpty() &&
                prefs.getBoolean(HIDE_KEY, true)
            val meta = JSONObject(prefs.getString(META_KEY, "{}") ?: "{}")
            // Hide balance (eye / Settings) masks widgets too, not just Home.
            hidden = hidden || meta.optBoolean("hideBalance")
            symbol = symbols[meta.optString("currency", "NPR")] ?: "रू"
            // Written by WidgetBridge.refresh() from the ACTIVE calendar.
            val snapRaw = prefs.getString(SNAPSHOT_KEY, "")
            if (!snapRaw.isNullOrEmpty()) {
                val snap = JSONObject(snapRaw)
                monthLabel = snap.optString("monthLabel", monthLabel)
                todayLabel = snap.optString("todayLabel", todayLabel)
                snapMonthStart = snap.optLong("monthStart", -1L)
                snapMonthEnd = snap.optLong("monthEnd", -1L)
                snapDayStart = snap.optLong("dayStart", -1L)
                snapDayEnd = snap.optLong("dayEnd", -1L)
            }

            val dbFile = File(context.applicationInfo.dataDir, "app_flutter/dhadda.sqlite")
            if (dbFile.exists()) {
                val db = SQLiteDatabase.openDatabase(
                    dbFile.absolutePath,
                    null,
                    SQLiteDatabase.OPEN_READONLY,
                )
                try {
                    val dayStart = midnight()
                    val dayEnd = midnight(Calendar.DAY_OF_MONTH)
                    val monthStart = Calendar.getInstance().apply {
                        set(Calendar.DAY_OF_MONTH, 1)
                        set(Calendar.HOUR_OF_DAY, 0)
                        set(Calendar.MINUTE, 0)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                    }.timeInMillis
                    val monthEnd = Calendar.getInstance().apply {
                        set(Calendar.DAY_OF_MONTH, 1)
                        set(Calendar.HOUR_OF_DAY, 0)
                        set(Calendar.MINUTE, 0)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                        add(Calendar.MONTH, 1)
                    }.timeInMillis

                    val fromDay = if (snapDayStart in 1..snapDayEnd - 1) snapDayStart else dayStart
                    val toDay = if (snapDayStart in 1..snapDayEnd - 1) snapDayEnd else dayEnd
                    val fromMonth = if (snapMonthStart in 1..snapMonthEnd - 1) snapMonthStart else monthStart
                    val toMonth = if (snapMonthStart in 1..snapMonthEnd - 1) snapMonthEnd else monthEnd

                    db.rawQuery(
                        "SELECT SUM(amount) FROM transactions " +
                            "WHERE type = 'expense' AND date >= ? AND date < ?",
                        arrayOf(fromDay.toString(), toDay.toString()),
                    ).use { c ->
                        if (c.moveToFirst() && !c.isNull(0)) today = c.getDouble(0)
                    }

                    db.rawQuery(
                        "SELECT type, SUM(amount) FROM transactions " +
                            "WHERE date >= ? AND date < ? GROUP BY type",
                        arrayOf(fromMonth.toString(), toMonth.toString()),
                    ).use { c ->
                        while (c.moveToNext()) {
                            val value = if (c.isNull(1)) 0.0 else c.getDouble(1)
                            when (c.getString(0)) {
                                "expense" -> spent = value
                                "income" -> income = value
                            }
                        }
                    }

                    // Seven-day spending, Monday-first (matches the app's
                    // date-picker week). Bars are normalized to the peak day
                    // so the chart always uses the full 0..100 range.
                    val weekCal = Calendar.getInstance().apply {
                        set(Calendar.HOUR_OF_DAY, 0)
                        set(Calendar.MINUTE, 0)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                    }
                    weekToday = (weekCal.get(Calendar.DAY_OF_WEEK) + 5) % 7
                    weekCal.add(Calendar.DAY_OF_MONTH, -weekToday)
                    val starts = LongArray(8)
                    for (i in 0..7) {
                        starts[i] = weekCal.timeInMillis
                        weekCal.add(Calendar.DAY_OF_MONTH, 1)
                    }
                    val daily = DoubleArray(7)
                    for (i in 0..6) {
                        db.rawQuery(
                            "SELECT IFNULL(SUM(amount), 0) FROM transactions " +
                                "WHERE type = 'expense' AND date >= ? AND date < ?",
                            arrayOf(starts[i].toString(), starts[i + 1].toString()),
                        ).use { c ->
                            if (c.moveToFirst()) daily[i] = c.getDouble(0)
                        }
                    }
                    weekTotal = daily.sum()
                    val peak = daily.maxOrNull() ?: 0.0
                    for (i in 0..6) {
                        weekValues[i] = if (peak <= 0.0) 0
                        else Math.min(100, Math.round(daily[i] / peak * 100.0).toInt())
                        val dayCal = Calendar.getInstance().apply { timeInMillis = starts[i] }
                        weekLabels.add(
                            (
                                dayCal.getDisplayName(
                                    Calendar.DAY_OF_WEEK,
                                    Calendar.SHORT,
                                    Locale.getDefault(),
                                ) ?: ""
                                ).take(1),
                        )
                    }

                    db.rawQuery(
                        "SELECT l.kind, l.principal, " +
                            "(SELECT IFNULL(SUM(amount), 0) FROM loan_topups t " +
                            " WHERE t.loan_id = l.id) AS topups, " +
                            "(SELECT IFNULL(SUM(amount), 0) FROM loan_repayments r " +
                            " WHERE r.loan_id = l.id) AS repaid, " +
                            "l.person " +
                            "FROM loans l",
                        null,
                    ).use { c ->
                        while (c.moveToNext()) {
                            val pendingCents =
                                Math.round(c.getDouble(1) * 100.0) +
                                    Math.round(c.getDouble(2) * 100.0) -
                                    Math.round(c.getDouble(3) * 100.0)
                            if (pendingCents <= 0L) continue
                            val pending = pendingCents / 100.0
                            val borrowed = c.getString(0) == "borrowed"
                            if (borrowed) ret += pending else receive += pending
                            val name = (c.getString(4) ?: "").trim()
                            if (name.isNotEmpty()) {
                                people.add(
                                    WidgetPerson(
                                        name,
                                        pending,
                                        if (borrowed) "out" else "in",
                                    ),
                                )
                            }
                        }
                    }

                    db.rawQuery(
                        "SELECT IFNULL(c.name, 'Other'), SUM(t.amount) AS total FROM transactions t " +
                            "LEFT JOIN categories c ON c.id = t.category_id " +
                            "WHERE t.type = 'expense' AND t.date >= ? AND t.date < ? " +
                            "GROUP BY t.category_id ORDER BY total DESC LIMIT 3",
                        arrayOf(fromMonth.toString(), toMonth.toString()),
                    ).use { c ->
                        while (c.moveToNext()) {
                            topCategories.add(WidgetCategory(c.getString(0) ?: "Other", c.getDouble(1)))
                        }
                    }

                    db.rawQuery(
                        "SELECT 'txn', t.type, IFNULL(c.name, ''), t.note, t.amount, t.date " +
                            "FROM transactions t LEFT JOIN categories c ON c.id = t.category_id WHERE t.date < ? " +
                            "UNION ALL " +
                            "SELECT 'loan', l.kind, '', l.person, l.principal, l.date_lent FROM loans l WHERE l.date_lent < ? " +
                            "ORDER BY 6 DESC LIMIT 3",
                        arrayOf(toDay.toString(), toDay.toString()),
                    ).use { c ->
                        val dayMs = 86_400_000L
                        while (c.moveToNext()) {
                            val isLoan = c.getString(0) == "loan"
                            val date = c.getLong(5)
                            val days = if (date >= fromDay) 0 else ((fromDay - date + dayMs - 1) / dayMs).toInt()
                            val day = when (days) {
                                0 -> "Today"
                                1 -> "Yesterday"
                                else -> "${days}d ago"
                            }
                            val note = (c.getString(3) ?: "").trim()
                            if (isLoan) {
                                val label = if (c.getString(1) == "borrowed") "Borrowed" else "Lent"
                                recent.add(WidgetEntry("loan", note, label + " · " + day, c.getDouble(4)))
                            } else {
                                val cat = (c.getString(2) ?: "").trim()
                                val kind = if (c.getString(1) == "income") "income" else "expense"
                                val title = if (note.isNotEmpty()) note else if (cat.isNotEmpty()) cat else "Entry"
                                val meta = if (note.isNotEmpty() && cat.isNotEmpty()) cat + " · " + day else day
                                recent.add(WidgetEntry(kind, title, meta, c.getDouble(4)))
                            }
                        }
                    }
                } finally {
                    db.close()
                }
            }
        } catch (e: Exception) {
            // A widget must never crash the launcher or leak a stack trace.
        }

        people.sortByDescending { it.amount }
        return WidgetData(
            hidden, symbol, today, spent, income, receive, ret,
            monthLabel, todayLabel, topCategories = topCategories,
            recent = recent, people = people.take(3),
            weekTotal = weekTotal,
            weekValues = weekValues.toList(),
            weekToday = weekToday,
            weekLabels = weekLabels,
        )
    }
}
