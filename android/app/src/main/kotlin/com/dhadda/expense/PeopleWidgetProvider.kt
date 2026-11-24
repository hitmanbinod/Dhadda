package com.dhadda.expense

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.util.Log
import android.view.View
import android.widget.RemoteViews

/**
 * People widget: three loan rows. The app writes wg_p{1..3}_name,
 * wg_p{1..3}_amount and wg_p{1..3}_dir ("in" or "out") to widget prefs;
 * this provider only paints them and never computes values.
 */
class PeopleWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val rows = intArrayOf(R.id.w_p1, R.id.w_p2, R.id.w_p3)
        val names = intArrayOf(R.id.w_p1_name, R.id.w_p2_name, R.id.w_p3_name)
        val amounts = intArrayOf(R.id.w_p1_amount, R.id.w_p2_amount, R.id.w_p3_amount)
        val ins = intArrayOf(R.id.w_p1_in, R.id.w_p2_in, R.id.w_p3_in)
        val outs = intArrayOf(R.id.w_p1_out, R.id.w_p2_out, R.id.w_p3_out)

        for (id in ids) {
            try {
                val prefs = context.getSharedPreferences(
                    "HomeWidgetPreferences",
                    Context.MODE_PRIVATE,
                )
                val views = RemoteViews(context.packageName, R.layout.widget_people)
                for (i in 0..2) {
                    val n = i + 1
                    val name = prefs.getString("wg_p${n}_name", "") ?: ""
                    if (name.isEmpty()) {
                        views.setViewVisibility(rows[i], View.GONE)
                        continue
                    }
                    views.setViewVisibility(rows[i], View.VISIBLE)
                    views.setTextViewText(names[i], name)
                    views.setTextViewText(
                        amounts[i],
                        prefs.getString("wg_p${n}_amount", "") ?: "",
                    )
                    val incoming = prefs.getString("wg_p${n}_dir", "in") == "in"
                    views.setViewVisibility(ins[i], if (incoming) View.VISIBLE else View.GONE)
                    views.setViewVisibility(outs[i], if (incoming) View.GONE else View.VISIBLE)
                    views.setTextColor(
                        amounts[i],
                        context.getColor(if (incoming) R.color.wg_income else R.color.wg_expense),
                    )
                }
                views.setOnClickPendingIntent(R.id.w_root, openLent(context, id * 10 + 8))
                manager.updateAppWidget(id, views)
            } catch (e: Exception) {
                Log.e("DhaddaWidget", "People update failed for widget $id", e)
            }
        }
    }

    private fun openLent(context: Context, requestCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(QUICK_ACTION_EXTRA, "lent")
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
