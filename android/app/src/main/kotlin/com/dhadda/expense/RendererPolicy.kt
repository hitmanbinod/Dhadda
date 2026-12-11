package com.dhadda.expense

import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Per-device renderer choice (see lib/renderer_policy.dart).
 *
 * Every device starts on Flutter's default renderer (Impeller). The Dart side
 * times real frames while the user scrolls; on a GPU that cannot draw the
 * app's blur in time it saves "skia", and from the next launch the engine is
 * started with `--enable-impeller=false`. After a session on Skia the Dart
 * side compares both and may switch back for good. Two Skia launches in a row
 * that never reach Dart also switch back for good (one can be a swipe-away or
 * a system kill during cold start, so a single miss is forgiven).
 *
 * Only a launch argument: if a future Flutter drops the Skia option, the
 * argument is ignored and the app simply runs on Impeller.
 */
object RendererPolicy {
    private const val PREFS = "dhadda_renderer"
    private const val KEY_RENDERER = "renderer"
    private const val KEY_DECIDED = "decided"
    private const val KEY_IMPELLER_MS = "impeller_raster_ms"
    // Counts consecutive launches that started on Skia and never reached Dart.
    // Reset to 0 once Dart is running. One such launch can be the user swiping
    // the app away or the system killing it during cold start, so only
    // MAX_UNCONFIRMED in a row mean Skia itself cannot start: go back for good.
    // Older builds stored this as a boolean; true counts as 1.
    private const val KEY_UNCONFIRMED = "skia_unconfirmed"
    private const val MAX_UNCONFIRMED = 2
    // FlutterShellArgs.ARG_KEY_TOGGLE_IMPELLER
    private const val EXTRA_IMPELLER = "enable-impeller"

    /** Renderer the engine of this launch was started with. */
    var active: String = "impeller"
        private set

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** The saved count; reads a legacy boolean (true = 1) without a cast error. */
    private fun unconfirmed(p: android.content.SharedPreferences): Int =
        when (val v = p.all[KEY_UNCONFIRMED]) {
            is Int -> v
            is Boolean -> if (v) 1 else 0
            else -> 0
        }

    /** Call before super.onCreate so the Flutter fragment sees the extra. */
    fun applyTo(context: Context, intent: Intent) {
        // A launcher-supplied value (benchmarks) wins over the saved choice.
        if (intent.hasExtra(EXTRA_IMPELLER)) {
            active = if (intent.getBooleanExtra(EXTRA_IMPELLER, true)) "impeller" else "skia"
            return
        }
        val p = prefs(context)
        active = p.getString(KEY_RENDERER, "impeller") ?: "impeller"
        if (active != "skia") return
        val missed = unconfirmed(p)
        if (missed >= MAX_UNCONFIRMED) {
            p.edit()
                .putString(KEY_RENDERER, "impeller")
                .putBoolean(KEY_DECIDED, true)
                .remove(KEY_UNCONFIRMED)
                .commit()
            active = "impeller"
            return
        }
        p.edit().putInt(KEY_UNCONFIRMED, missed + 1).commit()
        intent.putExtra(EXTRA_IMPELLER, false)
    }

    /** Also confirms that this launch's renderer reached Dart. */
    fun state(context: Context): Map<String, Any> {
        val p = prefs(context)
        if (unconfirmed(p) != 0) {
            p.edit().remove(KEY_UNCONFIRMED).apply()
        }
        return mapOf(
            "active" to active,
            "saved" to (p.getString(KEY_RENDERER, "impeller") ?: "impeller"),
            "decided" to p.getBoolean(KEY_DECIDED, false),
            "impellerRasterMs" to p.getFloat(KEY_IMPELLER_MS, 0f).toDouble(),
        )
    }

    /** "state" -> [state]; "save" stores the choice for the next launch. */
    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, "expense/renderer").setMethodCallHandler { call, result ->
            when (call.method) {
                "state" -> result.success(state(context))
                "save" -> {
                    save(
                        context,
                        call.argument<String>("renderer") ?: "impeller",
                        call.argument<Boolean>("decided") ?: false,
                        call.argument<Number>("impellerRasterMs")?.toDouble(),
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun save(context: Context, renderer: String, decided: Boolean, impellerRasterMs: Double?) {
        val e = prefs(context).edit()
            .putString(KEY_RENDERER, if (renderer == "skia") "skia" else "impeller")
            .putBoolean(KEY_DECIDED, decided)
        if (impellerRasterMs != null) e.putFloat(KEY_IMPELLER_MS, impellerRasterMs.toFloat())
        e.apply()
    }
}
