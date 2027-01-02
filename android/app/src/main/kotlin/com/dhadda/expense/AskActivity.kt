package com.dhadda.expense

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * The "What was this for?" sheet over whatever is on screen (lib/ask_sheet.dart).
 * Its engine holds no store: everything it does is a job for [AskWorker].
 */
class AskActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Before super: the Flutter fragment reads its engine args from the intent.
        if (RendererPolicy.args(this).isNotEmpty()) intent.putExtra("enable-impeller", false)
        super.onCreate(savedInstanceState)
        noAnimation()
    }

    override fun getBackgroundMode() = BackgroundMode.transparent

    override fun getDartEntrypointFunctionName() = "askSheetMain"

    override fun getDartEntrypointLibraryUri() = "package:expense/ask_sheet.dart"

    /** Another payment's notification was tapped: start over with it. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        recreate()
    }

    override fun finish() {
        super.finish()
        noAnimation()
    }

    @Suppress("DEPRECATION")
    private fun noAnimation() = overridePendingTransition(0, 0)

    private fun payment(): JSONObject? = try {
        JSONObject(intent.getStringExtra(AskNotification.EXTRA_JOB)!!)
    } catch (_: Exception) {
        null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/ask_sheet",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "payment" -> {
                    val job = payment()
                    if (job == null) {
                        result.success(null)
                    } else {
                        AskWorker.submit(this, job.put("do", "describe")) { result.success(it) }
                    }
                }
                "job" -> try {
                    AskWorker.submit(this, JSONObject(call.arguments as String)) { result.success(it) }
                } catch (_: Exception) {
                    result.success(null)
                }
                "close" -> {
                    result.success(null)
                    finish()
                }
                else -> result.notImplemented()
            }
        }
    }
}
