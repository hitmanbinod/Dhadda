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
 * People widget: the three largest outstanding balances, read from the app's
 * own data through WidgetSnapshot. "in" means the person owes you, "out"
 * means you owe them. The provider only paints ready-to-show values.
 */
class PeopleWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val rows = intArrayOf(R.id.w_p1, R.id.w_p2, R.id.w_p3)
        val avatars = intArrayOf(R.id.w_p1_avatar, R.id.w_p2_avatar, R.id.w_p3_avatar)
        val letters = intArrayOf(R.id.w_p1_letter, R.id.w_p2_letter, R.id.w_p3_letter)
        val names = intArrayOf(R.id.w_p1_name, R.id.w_p2_name, R.id.w_p3_name)
        val ins = intArrayOf(R.id.w_p1_in, R.id.w_p2_in, R.id.w_p3_in)
        val outs = intArrayOf(R.id.w_p1_out, R.id.w_p2_out, R.id.w_p3_out)
        val amounts = intArrayOf(R.id.w_p1_amount, R.id.w_p2_amount, R.id.w_p3_amount)
        val data = WidgetSnapshot.load(context)

        for (id in ids) {
            try {
                val views = RemoteViews(context.packageName, R.layout.widget_people)
                val net = data.toReceive - data.toReturn
                views.setTextViewText(R.id.w_net_amount, data.netAmount(net))
                views.setTextColor(
                    R.id.w_net_amount,
                    context.getColor(
                        when {
                            data.hidden || net == 0.0 -> R.color.wg_text2
                            net < 0 -> R.color.wg_expense
                            else -> R.color.wg_income
                        },
                    ),
                )

                for (i in 0..2) {
                    val person = data.people.getOrNull(i)
                    if (person == null || person.name.isEmpty()) {
                        views.setViewVisibility(rows[i], View.GONE)
                        continue
                    }
                    views.setViewVisibility(rows[i], View.VISIBLE)
                    val incoming = person.direction == "in"
                    views.setImageViewResource(
                        avatars[i],
                        if (incoming) R.drawable.widget_avatar_income
                        else R.drawable.widget_avatar_expense,
                    )
                    views.setTextViewText(
                        letters[i],
                        if (data.hidden) "•" else person.name.take(1).uppercase(),
                    )
                    views.setTextColor(
                        letters[i],
                        context.getColor(
                            if (incoming) R.color.widget_tint_mint_fg
                            else R.color.widget_tint_coral_fg,
                        ),
                    )
                    views.setTextViewText(names[i], if (data.hidden) "••••" else person.name)
                    views.setViewVisibility(ins[i], if (incoming) View.VISIBLE else View.GONE)
                    views.setViewVisibility(outs[i], if (incoming) View.GONE else View.VISIBLE)
                    views.setTextViewText(amounts[i], data.amount(person.amount))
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
