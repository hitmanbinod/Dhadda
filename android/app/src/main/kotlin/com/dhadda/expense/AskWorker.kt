package com.dhadda.expense

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * Hands jobs to whoever owns the store. The store keeps everything in memory
 * and writes whole lists, so two Dart isolates with one loaded would overwrite
 * each other: the owner is the main activity's engine while there is one, else
 * one headless engine. Channel "expense/ask"; the Dart side is
 * lib/sync/ask_alerts.dart. Everything here is touched on the main thread only.
 */
object AskWorker {
    const val PERMIT_CODE = 0x5E58
    private const val CHANNEL = "expense/ask"
    private const val PREFS = "dhadda_ask"
    private const val KEY_ON = "on"
    private const val JOB_MS = 20_000L
    private const val QUEUE_MS = 60_000L

    /** Kept after the last job, so that Undo is instant. */
    // Longer than "Saved" shows its Undo (payment_ask.dart), which needs what this
    // engine remembers once another payment has come in.
    private const val LINGER_MS = 35_000L

    private class Job(val json: String, val done: ((Any?) -> Unit)?) {
        val at = SystemClock.elapsedRealtime()
    }

    private class Owner(val engine: FlutterEngine, val headless: Boolean) {
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)

        /** Dart has loaded its store. */
        var ready = false
    }

    private val main = Handler(Looper.getMainLooper())
    private val queue = ArrayDeque<Job>()
    private val mains = mutableListOf<Owner>()
    private var headless: Owner? = null
    private var app: Context? = null
    private var running: Job? = null
    private var runner: Owner? = null
    private val idle = mutableListOf<MethodChannel.Result>()
    private val permits = mutableListOf<MethodChannel.Result>()

    /** A main engine must not load its store before this one is gone. */
    val waitingForHeadless get() = headless != null

    private val linger = Runnable { if (running == null) stopHeadless() }
    private val retry = Runnable { pump() }
    private val watchdog = Runnable {
        val job = running ?: return@Runnable
        if (runner?.headless == true) stopHeadless()
        finish(job, null)
    }

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun on(c: Context) = prefs(c).getBoolean(KEY_ON, false)

    /** Queues [job]; [done] gets Dart's answer, or null. From any thread. */
    fun submit(context: Context, job: JSONObject, done: ((Any?) -> Unit)? = null) {
        val c = context.applicationContext
        val json = job.toString()
        main.post {
            app = c
            queue.addLast(Job(json, done))
            pump()
        }
    }

    fun attachMain(activity: MainActivity, engine: FlutterEngine) {
        app = activity.applicationContext
        mains.removeAll { it.engine === engine }
        val owner = Owner(engine, false)
        mains.add(owner)
        listen(activity.applicationContext, activity, owner)
        if (runner?.headless != true) stopHeadless()
        pump()
    }

    fun detachMain(engine: FlutterEngine) {
        val owner = mains.firstOrNull { it.engine === engine } ?: return
        mains.remove(owner)
        owner.channel.setMethodCallHandler(null)
        if (runner === owner) {
            main.removeCallbacks(watchdog)
            // Jobs can run twice; run it again without the activity.
            running?.let { queue.addFirst(it) }
            running = null
            runner = null
        }
        // After the engine is destroyed, which happens right after this.
        main.post(retry)
    }

    private fun pump() {
        main.removeCallbacks(linger)
        main.removeCallbacks(retry)
        if (running != null) return
        val now = SystemClock.elapsedRealtime()
        var owner = mains.lastOrNull() ?: headless
        if (owner?.ready != true) {
            while (queue.firstOrNull()?.let { now - it.at >= QUEUE_MS } == true) {
                queue.removeFirst().done?.invoke(null)
            }
        }
        if (queue.isEmpty()) {
            if (headless != null) main.postDelayed(linger, LINGER_MS)
            return
        }
        if (owner == null) owner = startHeadless() ?: return
        if (!owner.ready) {
            main.postDelayed(retry, QUEUE_MS - (now - queue.first().at))
            return
        }
        val job = queue.removeFirst()
        val by = owner
        running = job
        runner = by
        main.postDelayed(watchdog, JOB_MS)
        by.channel.invokeMethod(
            "job",
            job.json,
            object : MethodChannel.Result {
                override fun success(result: Any?) = answered(job, by, result)
                override fun error(code: String, message: String?, details: Any?) =
                    answered(job, by, null)
                override fun notImplemented() = answered(job, by, null)
            },
        )
    }

    private fun answered(job: Job, by: Owner, result: Any?) {
        // A late answer: the job was dropped, or is running somewhere else.
        if (running === job && runner === by) finish(job, result)
    }

    private fun finish(job: Job, result: Any?) {
        main.removeCallbacks(watchdog)
        running = null
        runner = null
        job.done?.invoke(result)
        // Not from inside the engine's own answer.
        main.post {
            if (mains.isNotEmpty() && runner?.headless != true) stopHeadless()
            pump()
        }
    }

    private fun startHeadless(): Owner? {
        val c = app ?: return null
        return try {
            val loader = FlutterInjector.instance().flutterLoader()
            val args = RendererPolicy.args(c)
            loader.startInitialization(c)
            loader.ensureInitializationComplete(c, args)
            val engine = FlutterEngine(c, args)
            val owner = Owner(engine, true)
            headless = owner
            val messenger = engine.dartExecutor.binaryMessenger
            listen(c, null, owner)
            SmsBridge(c).register(messenger)
            PaymentAppsBridge(c, MethodChannel(messenger, "expense/payapps")).attach()
            MethodChannel(messenger, "expense/widget").setMethodCallHandler { call, result ->
                if (call.method == "refresh") {
                    refreshFromDart(c, call.arguments)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
            engine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "package:expense/sync/ask_worker.dart",
                    "askWorkerMain",
                ),
                listOf("--dhadda-docs=${c.getDir("flutter", Context.MODE_PRIVATE).path}"),
            )
            owner
        } catch (_: Exception) {
            stopHeadless()
            while (queue.isNotEmpty()) queue.removeFirst().done?.invoke(null)
            null
        }
    }

    private fun stopHeadless() {
        main.removeCallbacks(linger)
        val owner = headless ?: return
        headless = null
        owner.channel.setMethodCallHandler(null)
        owner.engine.destroy()
        idle.forEach { it.success(null) }
        idle.clear()
    }

    private fun listen(c: Context, activity: MainActivity?, owner: Owner) {
        owner.channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    owner.ready = true
                    result.success(null)
                    pump()
                }
                "idle" -> if (headless == null) result.success(null) else idle.add(result)
                "status" -> result.success(status(c))
                "setOn" -> {
                    setOn(c, call.argument<Boolean>("on") == true)
                    result.success(null)
                }
                "permit" -> if (activity == null) result.success(status(c)) else permit(activity, result)
                "openSettings" -> {
                    activity?.let { openSettings(it) }
                    result.success(null)
                }
                "show" -> {
                    (call.arguments as? Map<*, *>)?.let { AskNotification.show(c, it) }
                    result.success(null)
                }
                "cancel" -> {
                    AskNotification.cancel(c, call.argument<String>("tag").orEmpty())
                    result.success(null)
                }
                "cancelAll" -> {
                    AskNotification.cancelAll(c)
                    result.success(null)
                }
                "shown" -> result.success(AskNotification.shown(c))
                else -> result.notImplemented()
            }
        }
    }

    private fun granted(c: Context, permission: String) =
        ContextCompat.checkSelfPermission(c, permission) == PackageManager.PERMISSION_GRANTED

    private fun status(c: Context) = mapOf(
        "on" to on(c),
        "notify" to AskNotification.allowed(c),
        "sms" to granted(c, Manifest.permission.RECEIVE_SMS),
    )

    /** With the switch off the receiver is disabled: no SMS ever wakes the app. */
    private fun setOn(c: Context, on: Boolean) {
        prefs(c).edit().putBoolean(KEY_ON, on).commit()
        c.packageManager.setComponentEnabledSetting(
            ComponentName(c, SmsReceiver::class.java),
            if (on) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            } else {
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            },
            PackageManager.DONT_KILL_APP,
        )
    }

    private fun permit(activity: MainActivity, result: MethodChannel.Result) {
        val wanted = buildList {
            // Whoever uses only payment apps is not asked about SMS.
            if (granted(activity, Manifest.permission.READ_SMS)) add(Manifest.permission.RECEIVE_SMS)
            if (Build.VERSION.SDK_INT >= 33) add(Manifest.permission.POST_NOTIFICATIONS)
        }.filterNot { granted(activity, it) }
        if (wanted.isEmpty()) {
            result.success(status(activity))
            return
        }
        permits.add(result)
        if (permits.size > 1) return
        ActivityCompat.requestPermissions(activity, wanted.toTypedArray(), PERMIT_CODE)
    }

    fun onPermissions(c: Context, requestCode: Int): Boolean {
        if (requestCode != PERMIT_CODE) return false
        val answer = status(c)
        permits.forEach { it.success(answer) }
        permits.clear()
        return true
    }

    private fun openSettings(activity: MainActivity) {
        val intent = if (Build.VERSION.SDK_INT >= 26) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
        } else {
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", activity.packageName, null),
            )
        }
        try {
            activity.startActivity(intent)
        } catch (_: Exception) {
        }
    }
}
