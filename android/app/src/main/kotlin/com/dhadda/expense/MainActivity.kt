package com.dhadda.expense

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.core.app.ActivityCompat
import org.json.JSONObject
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val mdns by lazy { MdnsHelper(this) }
    private val sms by lazy { SmsBridge(this) }
    private val media by lazy { MediaBridge(this) }
    private val backup by lazy { BackupBridge(this) }
    private val widgetPicker by lazy { WidgetPickerBridge(this) }
    private var permResult: MethodChannel.Result? = null
    private var originalBrightness: Float? = null
    private var scrollBridge: ScrollCaptureBridge? = null
    private var miuiLongScreenshot: MiuiLongScreenshotBridge? = null

    companion object {
        const val PERM_CODE = 0x5E56
        const val PERM_NOTIF_CODE = 0x5E57
        const val MIUI_PROXY_TAG = "dhadda_miui_long_screenshot_proxy"
        /** Set by a widget tap, consumed by Dart on the next unlock/frame. */
        var pendingQuickAction: String? = null
        var actionChannel: MethodChannel? = null
    }

    /** Shortcuts use their own action/id; widget taps use the older extra. */
    private fun quickActionFrom(intent: Intent): String? =
        AppShortcuts.quickAction(intent) ?: intent.getStringExtra(QUICK_ACTION_EXTRA)

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        // Before super: the Flutter fragment reads its engine args from the intent.
        RendererPolicy.applyTo(this, intent)
        super.onCreate(savedInstanceState)
    }

    /**
     * Hands Dart the documents folder (path_provider's own `getDir("flutter")`
     * path), so the cold start's database open need not wait for
     * path_provider's JNI setup on the UI thread. See lib/app_paths.dart.
     */
    override fun getDartEntrypointArgs(): List<String> =
        (super.getDartEntrypointArgs() ?: emptyList()) +
            "--dhadda-docs=${getDir("flutter", MODE_PRIVATE).path}"

    override fun onPostResume() {
        super.onPostResume()
        registerScrollCapture()
    }

    /**
     * The FlutterView is created after [configureFlutterEngine], so look it up
     * in the hierarchy and retry briefly on a cold start. Registering on the
     * view (rather than the window) keeps callback bounds in Flutter's own
     * coordinate space.
     */
    private fun registerScrollCapture(attempt: Int = 0) {
        val flutterView = findFlutterView(window.decorView)
        if (flutterView == null) {
            if (attempt < 20) {
                window.decorView.postDelayed({ registerScrollCapture(attempt + 1) }, 100)
            }
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            scrollBridge?.let { flutterView.setScrollCaptureCallback(it) }
        }
        installMiuiProxy(flutterView)
    }

    /** HyperOS-style long screenshot proxy, added once over the Flutter view. */
    private fun installMiuiProxy(flutterView: FlutterView) {
        val bridge = miuiLongScreenshot ?: return
        val content = findViewById<FrameLayout>(android.R.id.content) ?: return
        if (content.findViewWithTag<View>(MIUI_PROXY_TAG) != null) return
        val proxy = MiuiLongScreenshotControlView(this, flutterView, bridge)
        proxy.tag = MIUI_PROXY_TAG
        content.addView(
            proxy,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )
    }

    private fun findFlutterView(view: View): FlutterView? {
        if (view is FlutterView) return view
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                val found = findFlutterView(view.getChildAt(i))
                if (found != null) return found
            }
        }
        return null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        quickActionFrom(intent)?.let { action ->
            pendingQuickAction = action
            actionChannel?.invokeMethod("action", action, null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        RendererPolicy.register(this, flutterEngine.dartExecutor.binaryMessenger)
        UpdateBridge(this).register(flutterEngine.dartExecutor.binaryMessenger)
        backup.register(flutterEngine.dartExecutor.binaryMessenger)
        // Haptics vocabulary: CONFIRM / REJECT exist from API 30; Dart falls
        // back to impacts below that, so "unsupported" is a normal answer.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/haptics",
        ).setMethodCallHandler { call, result ->
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
                result.success(false)
                return@setMethodCallHandler
            }
            val kind = when (call.method) {
                "confirm" -> android.view.HapticFeedbackConstants.CONFIRM
                "reject" -> android.view.HapticFeedbackConstants.REJECT
                else -> null
            }
            if (kind == null) {
                result.notImplemented()
            } else {
                result.success(window.decorView.performHapticFeedback(kind))
            }
        }
        // Cold start: Flutter consumes this once via takeQuickAction.
        quickActionFrom(intent)?.let {
            pendingQuickAction = it
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/widget",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "refresh" -> {
                    val payload = call.arguments
                    if (payload is Map<*, *>) {
                        getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
                            .edit()
                            .putString(
                                "flutter.widget_calendar_snapshot_v1",
                                JSONObject(payload).toString(),
                            )
                            .apply()
                    }
                    // Week widget keys: computed from the same snapshot the
                    // other widgets read, so its chart and total stay in sync.
                    val week = WidgetSnapshot.load(this)
                    getSharedPreferences("HomeWidgetPreferences", MODE_PRIVATE)
                        .edit()
                        .putString("wg_week_total", week.amount(week.weekTotal))
                        .putString("wg_week_values", week.weekValues.joinToString(","))
                        .putString("wg_week_today", week.weekToday.toString())
                        .putString("wg_week_labels", week.weekLabels.joinToString(","))
                        .apply()
                    refreshWidgets(this)
                    result.success(null)
                }
                "takeQuickAction" -> {
                    result.success(pendingQuickAction)
                    pendingQuickAction = null
                }
                else -> result.notImplemented()
            }
        }
        actionChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/widget_actions",
        )
        widgetPicker.install(flutterEngine)
        miuiLongScreenshot = MiuiLongScreenshotBridge(
            MethodChannel(
                flutterEngine.dartExecutor.binaryMessenger,
                "expense/long_screenshot",
            ),
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            scrollBridge = ScrollCaptureBridge(
                MethodChannel(
                    flutterEngine.dartExecutor.binaryMessenger,
                    "expense/scroll_capture",
                ),
            )
        }
        registerScrollCapture()
        val hostChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/host_service",
        )
        DhaddaHostService.channel = hostChannel
        hostChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    startService(Intent(this, DhaddaHostService::class.java))
                    result.success(true)
                }
                "stop" -> {
                    stopService(Intent(this, DhaddaHostService::class.java))
                    result.success(true)
                }
                "updateConnected" -> {
                    if (call.argument<Boolean>("connected") == true) {
                        DhaddaHostService.lastConnected = System.currentTimeMillis()
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/mdns",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "register" -> mdns.register(
                    result,
                    call.argument<String>("name") ?: "dhadda",
                    call.argument<String>("type") ?: "_http._tcp.",
                    call.argument<Int>("port") ?: 8080,
                )
                "unregister" -> {
                    mdns.unregister()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/sms",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "ensurePermission" -> sms.ensurePermission(result)
                "hasPermission" -> sms.hasPermission(result)
                "openSettings" -> sms.openSettings(result)
                "readInbox" -> sms.readInbox(
                    call.argument<Int>("limit") ?: 100,
                    call.argument<Number>("since")?.toLong(),
                    result,
                )
                "readAt" -> sms.readAt(
                    call.argument<Number>("date")?.toLong() ?: 0L,
                    result,
                )
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/media",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "takePhoto" -> media.takePhoto(result)
                "pickImages" -> media.pickImages(result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/brightness",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "raise" -> {
                    val attrs = window.attributes
                    if (originalBrightness == null) {
                        originalBrightness = attrs.screenBrightness
                    }
                    attrs.screenBrightness = 1.0f
                    window.attributes = attrs
                    result.success(true)
                }
                "restore" -> {
                    val saved = originalBrightness
                    if (saved != null) {
                        val attrs = window.attributes
                        attrs.screenBrightness = saved
                        window.attributes = attrs
                        originalBrightness = null
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "expense/perm",
        ).setMethodCallHandler { call, result ->
            if (call.method == "ensure") {
                val name = call.argument<String>("name")
                val notification = name == Manifest.permission.POST_NOTIFICATIONS
                if (name != Manifest.permission.CAMERA && !notification) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                if (ContextCompat.checkSelfPermission(this, name!!) ==
                    PackageManager.PERMISSION_GRANTED
                ) {
                    result.success(true)
                } else {
                    permResult = result
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(name),
                        if (notification) PERM_NOTIF_CODE else PERM_CODE,
                    )
                }
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (media.onResult(requestCode, resultCode, data)) return
        if (backup.onResult(requestCode, resultCode, data)) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (sms.onRequestPermissionsResult(
                requestCode, permissions, grantResults,
            )
        ) {
            return
        }
        if (requestCode == PERM_CODE || requestCode == PERM_NOTIF_CODE) {
            val ok = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            permResult?.success(ok)
            permResult = null
            return
        }
        super.onRequestPermissionsResult(
            requestCode,
            permissions,
            grantResults,
        )
    }
}
