package com.dhadda.expense

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.os.Build
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Data for the in-app widget picker and the "pin to home screen" request.
 *
 * Android has no public API to open the launcher's own widget picker, so the
 * shortcut opens a Flutter list of this app's providers instead. Tapping one
 * asks the default launcher to pin it; the user still confirms on home.
 */
class WidgetPickerBridge(private val context: Context) {
    companion object {
        const val CHANNEL = "expense/widget_picker"
    }

    private val manager: AppWidgetManager = AppWidgetManager.getInstance(context)

    fun install(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "list" -> result.success(providers())
                    "supported" -> result.success(canPin())
                    "pin" -> {
                        val component = call.argument<String>("component")
                        if (component.isNullOrEmpty()) {
                            result.success(false)
                        } else {
                            result.success(pin(component))
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun providers(): List<Map<String, Any?>> =
        manager.getInstalledProvidersForPackage(context.packageName, null)
            .map { info ->
                mapOf(
                    "component" to info.provider.className,
                    "label" to info.loadLabel(context.packageManager).toString(),
                    "description" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        info.loadDescription(context)?.toString().orEmpty()
                    } else {
                        ""
                    },
                    "width" to info.minWidth,
                    "height" to info.minHeight,
                )
            }
            .sortedBy { it["label"] as String }

    private fun canPin(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.isRequestPinAppWidgetSupported

    private fun pin(component: String): Boolean {
        if (!canPin()) return false
        return try {
            manager.requestPinAppWidget(
                ComponentName(context.packageName, component),
                null,
                null,
            )
        } catch (e: Exception) {
            false
        }
    }
}
