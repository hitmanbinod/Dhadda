package com.dhadda.expense

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.util.Log
import android.widget.RemoteViews

/**
 * Week widget: paints a ready-to-show total and a seven-day bar chart.
 * Values and labels are normalized by Dart; this provider only paints them.
 */
class WeekWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) {
            try {
                val prefs = context.getSharedPreferences(
                    "HomeWidgetPreferences",
                    Context.MODE_PRIVATE,
                )
                val views = RemoteViews(context.packageName, R.layout.widget_week)
                views.setTextViewText(
                    R.id.w_total,
                    prefs.getString("wg_week_total", "रू 5,430") ?: "रू 5,430",
                )
                val values = prefs.getString("wg_week_values", "")
                    ?.split(',')
                    ?.mapNotNull { it.trim().toIntOrNull() }
                    ?: emptyList()
                val labels = prefs.getString("wg_week_labels", "")
                    ?.split(',')
                    ?.map { it.trim() }
                    ?: emptyList()
                val today = prefs.getString("wg_week_today", "-1")
                    ?.trim()?.toIntOrNull() ?: -1
                WeekChart.render(context, values, today, labels)?.let {
                    views.setImageViewBitmap(R.id.w_chart, it)
                }
                views.setOnClickPendingIntent(R.id.w_root, openInsights(context, id * 10 + 9))
                manager.updateAppWidget(id, views)
            } catch (e: Exception) {
                Log.e("DhaddaWidget", "Week update failed for widget $id", e)
            }
        }
    }

    private fun openInsights(context: Context, requestCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(QUICK_ACTION_EXTRA, "insights")
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
