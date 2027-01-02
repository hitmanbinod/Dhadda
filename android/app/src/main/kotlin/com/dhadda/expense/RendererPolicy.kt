package com.dhadda.expense

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.content.Intent
import android.os.Build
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
 * The other way round (Android 11+): if the last run ended in a native crash
 * while on Impeller, this launch uses Skia and keeps it. Impeller's Vulkan
 * path crashes inside some phones' graphics drivers, before or without any
 * slow frame to measure. Done once per Android version, so a crash that has
 * nothing to do with drawing cannot flip the renderer back and forth. A native
 * crash on Skia goes back to Impeller by the same rule, also once, so a phone
 * is never left on a renderer that crashes at every start.
 *
 * The measuring and the decision rule live in Dart (policy_v 2): this object
 * only stores what Dart sends and reports it back, plus the launch argument.
 * New keys (old ones stay readable, so a downgrade does not corrupt anything):
 * policy_v, sdk (Build.VERSION.SDK_INT of the decision), hist (raster-time
 * histogram) and gestures (see lib/renderer_policy.dart).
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
    private const val KEY_POLICY_V = "policy_v"
    private const val KEY_SDK = "sdk"
    private const val KEY_HIST = "hist"
    private const val KEY_GESTURES = "gestures"
    // Android version on which a native crash already moved this app to Skia.
    private const val KEY_CRASH_SDK = "crash_sdk"
    // The same for the way back: a native crash on Skia, to Impeller.
    private const val KEY_SKIA_CRASH_SDK = "skia_crash_sdk"
    // The policy version whose layout [switchedAfterCrash] writes; same
    // as policyVersion in lib/renderer_policy.dart.
    private const val POLICY_V = 2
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

    // Flutter's arguments are fixed by the first engine of the process, which
    // may not be MainActivity's: the renderer that one got, else null.
    private var first: String? = null
    private var launched = false

    /** The arguments for an engine that is not MainActivity's. */
    fun args(context: Context): Array<String> {
        if (!launched && first == null) {
            first = prefs(context).getString(KEY_RENDERER, "impeller") ?: "impeller"
        }
        return if ((first ?: active) == "skia") arrayOf("--enable-impeller=false") else emptyArray()
    }

    /** Call before super.onCreate so the Flutter fragment sees the extra. */
    fun applyTo(context: Context, intent: Intent) {
        // This process already runs a renderer: report it, and count no launch.
        first?.let {
            active = it
            if (it == "skia") intent.putExtra(EXTRA_IMPELLER, false)
            return
        }
        launched = true
        // A launcher-supplied value (benchmarks) wins over the saved choice.
        if (intent.hasExtra(EXTRA_IMPELLER)) {
            active = if (intent.getBooleanExtra(EXTRA_IMPELLER, true)) "impeller" else "skia"
            return
        }
        val p = prefs(context)
        active = p.getString(KEY_RENDERER, "impeller") ?: "impeller"
        if (active == "skia") {
            if (switchedAfterCrash(context, p, KEY_SKIA_CRASH_SDK, "impeller")) active = "impeller"
        } else if (switchedAfterCrash(context, p, KEY_CRASH_SDK, "skia")) {
            active = "skia"
        }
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

    /**
     * True when the last run crashed natively; [to] is then saved for good.
     * [doneKey] remembers the Android version this switch was made on: each
     * way happens once, so this always ends.
     */
    private fun switchedAfterCrash(
        context: Context,
        p: android.content.SharedPreferences,
        doneKey: String,
        to: String,
    ): Boolean {
        val sdk = Build.VERSION.SDK_INT
        if (sdk < Build.VERSION_CODES.R || p.getInt(doneKey, 0) == sdk) return false
        val last = try {
            context.getSystemService(ActivityManager::class.java)
                ?.getHistoricalProcessExitReasons(context.packageName, 0, 1)
                ?.firstOrNull()
        } catch (_: Exception) {
            null
        }
        if (last?.reason != ApplicationExitInfo.REASON_CRASH_NATIVE) return false
        p.edit()
            .putString(KEY_RENDERER, to)
            .putBoolean(KEY_DECIDED, true)
            .putInt(KEY_POLICY_V, POLICY_V)
            .putInt(KEY_SDK, sdk)
            .putInt(doneKey, sdk)
            .remove(KEY_UNCONFIRMED)
            .commit()
        return true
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
            "policyV" to p.getInt(KEY_POLICY_V, 0),
            "sdk" to p.getInt(KEY_SDK, -1),
            "currentSdk" to Build.VERSION.SDK_INT,
            "hist" to (p.getString(KEY_HIST, "") ?: ""),
            "gestures" to p.getInt(KEY_GESTURES, 0),
            "bench" to context.packageName.endsWith(".bench"),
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
                        call.argument<Number>("sdk")?.toInt(),
                        call.argument<Number>("policyV")?.toInt(),
                        call.argument<String>("hist"),
                        call.argument<Number>("gestures")?.toInt(),
                    )
                    result.success(null)
                }
                "progress" -> {
                    prefs(context).edit()
                        .putString(KEY_HIST, call.argument<String>("hist") ?: "")
                        .putInt(KEY_GESTURES, call.argument<Number>("gestures")?.toInt() ?: 0)
                        .apply()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Null extras leave their key as it is. */
    fun save(
        context: Context,
        renderer: String,
        decided: Boolean,
        impellerRasterMs: Double?,
        sdk: Int? = null,
        policyV: Int? = null,
        hist: String? = null,
        gestures: Int? = null,
    ) {
        val e = prefs(context).edit()
            .putString(KEY_RENDERER, if (renderer == "skia") "skia" else "impeller")
            .putBoolean(KEY_DECIDED, decided)
        if (impellerRasterMs != null) e.putFloat(KEY_IMPELLER_MS, impellerRasterMs.toFloat())
        if (sdk != null) e.putInt(KEY_SDK, sdk)
        if (policyV != null) e.putInt(KEY_POLICY_V, policyV)
        if (hist != null) e.putString(KEY_HIST, hist)
        if (gestures != null) e.putInt(KEY_GESTURES, gestures)
        e.apply()
    }
}
