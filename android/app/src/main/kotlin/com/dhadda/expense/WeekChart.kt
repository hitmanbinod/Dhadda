package com.dhadda.expense

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF

/** Paints the seven-day bar chart into a fixed-size bitmap for RemoteViews. */
object WeekChart {
    private const val WIDTH = 480
    private const val HEIGHT = 160
    private const val SLOTS = 7
    private const val TOP = 8f
    private const val BASE = 122f
    private const val LETTER_BASELINE = 150f

    /** Returns null on any error so the caller never sets a broken bitmap. */
    fun render(
        context: Context,
        values: List<Int>,
        todayIndex: Int,
        labels: List<String>,
    ): Bitmap? = try {
        val bitmap = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val bar = Paint(Paint.ANTI_ALIAS_FLAG)
        val letter = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = context.getColor(R.color.wg_text2)
            textAlign = Paint.Align.CENTER
            textSize = 22f
        }
        val slot = WIDTH / SLOTS.toFloat()
        val barWidth = slot - 16f
        for (i in 0 until SLOTS) {
            val raw = values.getOrNull(i) ?: 0
            val value = Math.max(0, Math.min(100, raw))
            val height = Math.max(18f, (BASE - TOP) * value / 100f)
            bar.color = context.getColor(
                if (i == todayIndex) R.color.wg_expense else R.color.wg_pill,
            )
            val left = i * slot + 8f
            canvas.drawRoundRect(
                RectF(left, BASE - height, left + barWidth, BASE),
                8f,
                8f,
                bar,
            )
            val label = labels.getOrNull(i).orEmpty()
            if (label.isNotEmpty()) {
                canvas.drawText(label, left + barWidth / 2f, LETTER_BASELINE, letter)
            }
        }
        bitmap
    } catch (e: Exception) {
        null
    }
}
