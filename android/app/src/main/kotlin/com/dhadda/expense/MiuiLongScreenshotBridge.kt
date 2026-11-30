package com.dhadda.expense

import android.content.Context
import android.graphics.Bitmap
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.ScrollView
import io.flutter.plugin.common.MethodChannel

/**
 * HyperOS (like older MIUI) does not use Android's ScrollCaptureCallback for
 * its "Scroll" screenshot. It walks the view hierarchy looking for a visible
 * View that reports `canScrollVertically(1)`, drives it with `scrollBy`, and
 * reads its drawing cache. Flutter's surface answers none of those.
 *
 * [MiuiLongScreenshotControlView] is an invisible ScrollView placed over the
 * Flutter view so the system finds a target. Its scroll answers come from a
 * cached state that Dart pushes on every scroll, and its scroll commands are
 * forwarded to Flutter's active scrollable over a MethodChannel.
 */
class MiuiLongScreenshotBridge(private val channel: MethodChannel) {
    @Volatile
    var canDown = false

    @Volatile
    var canUp = false

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "state" -> {
                    canDown = call.argument<Boolean>("canDown") ?: false
                    canUp = call.argument<Boolean>("canUp") ?: false
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun scrollBy(dy: Int) {
        channel.invokeMethod(
            "scrollBy",
            mapOf("dy" to dy),
            object : MethodChannel.Result {
                override fun success(result: Any?) = Unit
                override fun error(
                    errorCode: String,
                    errorMessage: String?,
                    errorDetails: Any?,
                ) = Unit

                override fun notImplemented() = Unit
            },
        )
    }

}

/** Transparent native scrollable that HyperOS can drive and capture. */
@Suppress("DEPRECATION")
class MiuiLongScreenshotControlView(
    context: Context,
    private val contentView: View,
    private val bridge: MiuiLongScreenshotBridge,
) : ScrollView(context) {
    init {
        alpha = 0f
        isFillViewport = true
        isVerticalScrollBarEnabled = false
        isHorizontalScrollBarEnabled = false
        overScrollMode = View.OVER_SCROLL_NEVER
        isClickable = false
        isFocusable = false
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO

        val wrapper = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            addView(
                View(context),
                LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    Int.MAX_VALUE,
                ),
            )
        }
        addView(
            wrapper,
            LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ),
        )
    }

    override fun canScrollVertically(direction: Int): Boolean =
        if (direction > 0) bridge.canDown else bridge.canUp

    override fun scrollBy(x: Int, y: Int) {
        super.scrollBy(x, y)
        bridge.scrollBy(y)
    }

    override fun setDrawingCacheEnabled(enabled: Boolean) {
        super.setDrawingCacheEnabled(enabled)
        contentView.isDrawingCacheEnabled = enabled
    }

    override fun isDrawingCacheEnabled(): Boolean = contentView.isDrawingCacheEnabled

    override fun buildDrawingCache(autoScale: Boolean) {
        super.buildDrawingCache(autoScale)
        contentView.buildDrawingCache(autoScale)
    }

    override fun getDrawingCache(autoScale: Boolean): Bitmap? =
        contentView.drawingCache ?: super.getDrawingCache(autoScale)

    override fun destroyDrawingCache() {
        super.destroyDrawingCache()
        contentView.destroyDrawingCache()
    }

    // Never consume touches: the real Flutter UI underneath stays interactive.
    override fun onInterceptTouchEvent(ev: MotionEvent): Boolean = false

    override fun onTouchEvent(ev: MotionEvent): Boolean = false
}
