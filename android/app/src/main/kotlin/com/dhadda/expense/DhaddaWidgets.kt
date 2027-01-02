package com.dhadda.expense

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject

const val QUICK_ACTION_EXTRA = "dhadda_quick_action"

/** The "refresh" half of channel "expense/widget": lib/widget_bridge.dart. */
fun refreshFromDart(context: Context, payload: Any?) {
    if (payload is Map<*, *>) {
        context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .edit()
            .putString("flutter.widget_calendar_snapshot_v1", JSONObject(payload).toString())
            .apply()
    }
    // Week widget keys: computed from the same snapshot the other widgets
    // read, so its chart and total stay in sync.
    val week = WidgetSnapshot.load(context)
    context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
        .edit()
        .putString("wg_week_total", week.amount(week.weekTotal))
        .putString("wg_week_values", week.weekValues.joinToString(","))
        .putString("wg_week_today", week.weekToday.toString())
        .putString("wg_week_labels", week.weekLabels.joinToString(","))
        .apply()
    refreshWidgets(context)
}

private fun launch(context: Context, action: String?, requestCode: Int): PendingIntent {
    val intent = Intent(context, MainActivity::class.java).apply {
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or
            Intent.FLAG_ACTIVITY_CLEAR_TOP or
            Intent.FLAG_ACTIVITY_SINGLE_TOP
        if (action != null) putExtra(QUICK_ACTION_EXTRA, action)
    }
    return PendingIntent.getActivity(
        context,
        requestCode,
        intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

private fun render(
    context: Context,
    manager: AppWidgetManager,
    ids: IntArray,
    layout: Int,
    fill: (RemoteViews, WidgetData) -> Unit,
) {
    val data = WidgetSnapshot.load(context)
    for (id in ids) {
        try {
            val views = RemoteViews(context.packageName, layout)
            views.setOnClickPendingIntent(R.id.widget_root, launch(context, null, id * 10))
            fill(views, data)
            manager.updateAppWidget(id, views)
        } catch (e: Exception) {
            Log.e("DhaddaWidget", "update failed for widget $id", e)
        }
    }
}

class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
    ) {
        render(context, manager, ids, R.layout.widget_today) { views, data ->
            views.setTextViewText(R.id.widget_today_date, data.todayLabel)
            views.setTextViewText(R.id.widget_today_amount, data.amount(data.todaySpend))
            views.setTextViewText(
                R.id.widget_today_note,
                if (data.hidden) "Amounts hidden · open app to see"
                else "Add transaction  ›",
            )
            views.setOnClickPendingIntent(R.id.widget_today_add, launch(context, "expense", 4001))
        }
    }
}

class MonthWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
    ) {
        render(context, manager, ids, R.layout.widget_month) { views, data ->
            views.setTextViewText(R.id.widget_month_label, data.monthLabel)
            views.setTextViewText(R.id.widget_month_spent, data.amount(data.monthSpend))
            views.setTextViewText(R.id.widget_month_income, data.amount(data.monthIncome))
            views.setTextViewText(
                R.id.widget_month_balance,
                data.signedAmount(data.monthIncome - data.monthSpend),
            )
        }
    }
}

class LentWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
    ) {
        render(context, manager, ids, R.layout.widget_lent) { views, data ->
            views.setTextViewText(
                R.id.widget_lent_receive_amount,
                data.amount(data.toReceive),
            )
            views.setTextViewText(
                R.id.widget_lent_return_amount,
                data.amount(data.toReturn),
            )
        }
    }
}

class QuickAddWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        manager: AppWidgetManager,
        ids: IntArray,
    ) {
        for (id in ids) {
        try {
            val views = RemoteViews(context.packageName, R.layout.widget_quickadd)
            views.setOnClickPendingIntent(R.id.widget_add_expense, launch(context, "expense", id * 10 + 1))
            views.setOnClickPendingIntent(R.id.widget_add_income, launch(context, "income", id * 10 + 2))
            views.setOnClickPendingIntent(R.id.widget_add_lent, launch(context, "lent", id * 10 + 3))
            manager.updateAppWidget(id, views)
        } catch (e: Exception) {
            Log.e("DhaddaWidget", "Quick update failed for widget $id", e)
        }
        }
    }
}

class StripWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids, R.layout.widget_strip) { views, data ->
            val balance = data.monthIncome - data.monthSpend
            val empty = data.monthIncome <= 0.0 && data.monthSpend <= 0.0
            views.setTextViewText(R.id.widget_strip_month, data.monthLabel.substringBefore(' '))
            views.setTextViewText(R.id.widget_strip_balance, data.signedAmount(balance))
            views.setTextColor(
                R.id.widget_strip_balance,
                context.getColor(
                    when {
                        empty -> R.color.widget_muted
                        balance < 0 -> R.color.widget_tint_coral_fg
                        else -> R.color.widget_tint_mint_fg
                    }
                ),
            )
            views.setTextViewText(R.id.widget_strip_spent, data.amount(data.monthSpend))
            views.setTextViewText(R.id.widget_strip_income, data.amount(data.monthIncome))
            val pct = when {
                data.hidden -> 0
                data.monthIncome > 0.0 ->
                    Math.min(100L, Math.round(data.monthSpend / data.monthIncome * 100.0)).toInt()
                data.monthSpend > 0.0 -> 100
                else -> 0
            }
            views.setProgressBar(R.id.widget_strip_bar, 100, pct, false)
            views.setViewVisibility(R.id.widget_strip_lock, if (data.hidden) View.VISIBLE else View.GONE)
        }
    }
}

class TopSpendWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids, R.layout.widget_topspend) { views, data ->
            val rows = intArrayOf(R.id.widget_topspend_row1, R.id.widget_topspend_row2, R.id.widget_topspend_row3)
            val names = intArrayOf(R.id.widget_topspend_name1, R.id.widget_topspend_name2, R.id.widget_topspend_name3)
            val amts = intArrayOf(R.id.widget_topspend_amt1, R.id.widget_topspend_amt2, R.id.widget_topspend_amt3)
            val bars = intArrayOf(R.id.widget_topspend_bar1, R.id.widget_topspend_bar2, R.id.widget_topspend_bar3)
            val top = data.topCategories.firstOrNull()?.amount ?: 0.0
            for (i in 0..2) {
                val item = data.topCategories.getOrNull(i)
                if (item == null) {
                    views.setViewVisibility(rows[i], View.GONE)
                    continue
                }
                views.setViewVisibility(rows[i], View.VISIBLE)
                views.setTextViewText(names[i], item.name)
                views.setTextViewText(amts[i], data.amount(item.amount))
                val pct = if (data.hidden || top <= 0.0) 0 else Math.round(item.amount / top * 100.0).toInt()
                views.setProgressBar(bars[i], 100, pct, false)
            }
            views.setViewVisibility(
                R.id.widget_topspend_empty,
                if (data.topCategories.isEmpty()) View.VISIBLE else View.GONE,
            )
            views.setViewVisibility(R.id.widget_topspend_lock, if (data.hidden) View.VISIBLE else View.GONE)
        }
    }
}

class RecentWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids, R.layout.widget_recent) { views, data ->
            val rows = intArrayOf(R.id.widget_recent_row1, R.id.widget_recent_row2, R.id.widget_recent_row3)
            val avatars = intArrayOf(R.id.widget_recent_av1, R.id.widget_recent_av2, R.id.widget_recent_av3)
            val letters = intArrayOf(R.id.widget_recent_letter1, R.id.widget_recent_letter2, R.id.widget_recent_letter3)
            val titles = intArrayOf(R.id.widget_recent_title1, R.id.widget_recent_title2, R.id.widget_recent_title3)
            val metas = intArrayOf(R.id.widget_recent_meta1, R.id.widget_recent_meta2, R.id.widget_recent_meta3)
            val amts = intArrayOf(R.id.widget_recent_amt1, R.id.widget_recent_amt2, R.id.widget_recent_amt3)
            for (i in 0..2) {
                val e = data.recent.getOrNull(i)
                if (e == null) {
                    views.setViewVisibility(rows[i], View.GONE)
                    continue
                }
                views.setViewVisibility(rows[i], View.VISIBLE)
                val color = when (e.kind) {
                    "income" -> R.color.widget_tint_mint_fg
                    "loan" -> R.color.widget_tint_slate_fg
                    else -> R.color.widget_tint_coral_fg
                }
                val circle = when (e.kind) {
                    "income" -> R.drawable.widget_avatar_income
                    "loan" -> R.drawable.widget_avatar_lent
                    else -> R.drawable.widget_avatar_expense
                }
                views.setImageViewResource(avatars[i], circle)
                views.setTextViewText(letters[i], if (data.hidden) "•" else e.title.take(1).uppercase())
                views.setTextColor(letters[i], context.getColor(color))
                views.setTextViewText(titles[i], if (data.hidden) "••••" else e.title)
                views.setTextViewText(metas[i], e.meta)
                val shown = when {
                    data.hidden -> "••••"
                    e.kind == "income" -> "+" + data.amount(e.amount)
                    e.kind == "expense" -> "-" + data.amount(e.amount)
                    else -> data.amount(e.amount)
                }
                views.setTextViewText(amts[i], shown)
                views.setTextColor(amts[i], context.getColor(color))
            }
            views.setViewVisibility(R.id.widget_recent_empty, if (data.recent.isEmpty()) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_recent_lock, if (data.hidden) View.VISIBLE else View.GONE)
        }
    }
}

/** Called from Flutter on resume so widgets never lag behind the app. */
fun refreshWidgets(context: Context) {
    val manager = AppWidgetManager.getInstance(context)
    for (provider in arrayOf(
        TodayWidget::class.java,
        MonthWidget::class.java,
        LentWidget::class.java,
        QuickAddWidget::class.java,
        StripWidget::class.java,
        TopSpendWidget::class.java,
        RecentWidget::class.java,
        PeopleWidgetProvider::class.java,
        WeekWidgetProvider::class.java,
    )) {
        val ids = manager.getAppWidgetIds(ComponentName(context, provider))
        if (ids.isEmpty()) continue
        val intent = Intent(context, provider).apply {
            action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
        }
        context.sendBroadcast(intent)
    }
}
