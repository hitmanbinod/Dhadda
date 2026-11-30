package com.dhadda.expense

import android.graphics.BitmapFactory
import android.graphics.Rect
import android.os.Build
import android.os.CancellationSignal
import android.view.ScrollCaptureCallback
import android.view.ScrollCaptureSession
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodChannel
import java.util.function.Consumer

/**
 * Android's scrolling screenshot ("Capture more" on AOSP, "Scroll" in Xiaomi's
 * screenshot preview) only finds a target when a window view implements a
 * [ScrollCaptureCallback]. Flutter renders into a single surface and registers
 * none, so Dhadda only ever produced a single-page screenshot.
 *
 * This bridge is registered on the FlutterView. It asks Dart which scrollable
 * is visible, drives it tile by tile, and draws each rasterised frame into the
 * session surface. The original scroll offset is restored when capture ends.
 */
@RequiresApi(Build.VERSION_CODES.S)
class ScrollCaptureBridge(private val channel: MethodChannel) :
    ScrollCaptureCallback {
    private var generation = 0
    private var bounds = Rect()
    private var dpr = 1f
    private var startOffset = 0f
    private var deltaPx = 0

    private fun invoke(
        method: String,
        args: Map<String, Any> = emptyMap(),
        ok: (Map<*, *>) -> Unit,
        fail: () -> Unit,
    ) {
        val gen = generation
        channel.invokeMethod(method, args, object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (gen != generation) return
                if (result is Map<*, *>) ok(result) else fail()
            }

            override fun error(
                errorCode: String,
                errorMessage: String?,
                errorDetails: Any?,
            ) {
                if (gen == generation) fail()
            }

            override fun notImplemented() {
                if (gen == generation) fail()
            }
        })
    }

    override fun onScrollCaptureSearch(
        signal: CancellationSignal,
        onReady: Consumer<Rect>,
    ) {
        val gen = ++generation
        invoke("describe", ok = { result ->
            if (gen != generation || signal.isCanceled) {
                onReady.accept(Rect())
                return@invoke
            }
            val left = (result["left"] as? Number)?.toFloat()
            val top = (result["top"] as? Number)?.toFloat()
            val width = (result["width"] as? Number)?.toFloat()
            val height = (result["height"] as? Number)?.toFloat()
            if (left == null || top == null || width == null || height == null ||
                width <= 0 || height <= 0
            ) {
                onReady.accept(Rect())
                return@invoke
            }
            dpr = (result["dpr"] as? Number)?.toFloat() ?: 1f
            startOffset = (result["offset"] as? Number)?.toFloat() ?: 0f
            bounds = Rect(
                left.toInt(),
                top.toInt(),
                (left + width).toInt(),
                (top + height).toInt(),
            )
            onReady.accept(bounds)
        }, fail = { onReady.accept(Rect()) })
    }

    override fun onScrollCaptureStart(
        session: ScrollCaptureSession,
        signal: CancellationSignal,
        onReady: Runnable,
    ) {
        generation++
        deltaPx = 0
        invoke("prepare", ok = { onReady.run() }, fail = { onReady.run() })
    }

    override fun onScrollCaptureImageRequest(
        session: ScrollCaptureSession,
        signal: CancellationSignal,
        captureArea: Rect,
        onComplete: Consumer<Rect>,
    ) {
        val gen = generation
        val target = startOffset + (captureArea.top + deltaPx) / dpr
        invoke(
            "capture",
            mapOf("target" to target.toDouble()),
            ok = { result ->
                if (gen != generation || signal.isCanceled) {
                    onComplete.accept(Rect())
                    return@invoke
                }
                val bytes = result["bytes"] as? ByteArray
                val actual = (result["offset"] as? Number)?.toDouble()
                if (bytes == null || bytes.isEmpty() || actual == null) {
                    onComplete.accept(Rect())
                    return@invoke
                }
                val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                if (bitmap == null) {
                    onComplete.accept(Rect())
                    return@invoke
                }
                val moved = ((actual - startOffset) * dpr).toInt()
                val canvas = session.surface.lockCanvas(null)
                canvas.drawBitmap(bitmap, 0f, moved.toFloat(), null)
                session.surface.unlockCanvasAndPost(canvas)
                val captured = Rect(
                    maxOf(captureArea.left, 0),
                    maxOf(captureArea.top, moved),
                    minOf(captureArea.right, bounds.width()),
                    minOf(captureArea.bottom, moved + bitmap.height),
                )
                bitmap.recycle()
                deltaPx = moved
                onComplete.accept(if (captured.isEmpty) Rect() else captured)
            },
            fail = { onComplete.accept(Rect()) },
        )
    }

    override fun onScrollCaptureEnd(onReady: Runnable) {
        generation++
        channel.invokeMethod("finish", emptyMap<Any, Any>(), object :
            MethodChannel.Result {
            override fun success(result: Any?) = onReady.run()
            override fun error(
                errorCode: String,
                errorMessage: String?,
                errorDetails: Any?,
            ) = onReady.run()

            override fun notImplemented() = onReady.run()
        })
    }

}
