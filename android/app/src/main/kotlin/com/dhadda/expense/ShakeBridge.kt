package com.dhadda.expense

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.math.sqrt

/**
 * Tells Dart about a shake, between "start" and "stop" only: Dart stops it
 * whenever Dhadda is not in front. The sensor needs no permission and nothing
 * it says is kept. Dart side: lib/shake.dart.
 */
class ShakeBridge(context: Context) : SensorEventListener {
    private val sensors = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val sensor: Sensor? = sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    private val shake = ShakeDetector()
    private var channel: MethodChannel? = null
    private var on = false

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "expense/shake").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "supported" -> result.success(sensor != null)
                    "start" -> {
                        start()
                        result.success(null)
                    }
                    "stop" -> {
                        stop()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun start() {
        if (on || sensor == null) return
        shake.reset()
        on = sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
    }

    fun stop() {
        if (on) sensors.unregisterListener(this)
        on = false
    }

    override fun onSensorChanged(event: SensorEvent) {
        val (x, y, z) = event.values
        if (shake.add(x, y, z, event.timestamp / 1_000_000)) {
            channel?.invokeMethod("shake", null)
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}

/**
 * A shake is the phone going back and forth hard: [TURNS] strong pushes, each
 * against the one before it, within [WITHIN_MS]. Putting the phone down, a
 * step or a drop is one push, or several the same way, and does not count.
 */
class ShakeDetector {
    private val gravity = FloatArray(3)
    private val last = FloatArray(3)
    private var settled = false
    private var turns = 0
    private var firstMs = 0L
    private var lastMs = 0L
    private var quietUntil = 0L

    fun reset() {
        settled = false
        turns = 0
        quietUntil = 0
    }

    fun add(x: Float, y: Float, z: Float, ms: Long): Boolean {
        val raw = floatArrayOf(x, y, z)
        if (!settled) {
            raw.copyInto(gravity)
            settled = true
            return false
        }
        // What changes slowly is gravity; the rest is the hand.
        val push = FloatArray(3)
        for (i in 0..2) {
            gravity[i] = 0.9f * gravity[i] + 0.1f * raw[i]
            push[i] = raw[i] - gravity[i]
        }
        if (ms < quietUntil || length(push) < STRONG) return false
        if (turns > 0 && ms - firstMs > WITHIN_MS) turns = 0
        val against = push[0] * last[0] + push[1] * last[1] + push[2] * last[2] < 0
        // The same push goes on over several readings.
        if (turns > 0 && (!against || ms - lastMs < APART_MS)) return false
        if (turns == 0) firstMs = ms
        turns++
        lastMs = ms
        push.copyInto(last)
        if (turns < TURNS) return false
        turns = 0
        quietUntil = ms + QUIET_MS
        return true
    }

    private fun length(v: FloatArray) = sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])

    companion object {
        /** In m/s², gravity taken off. Walking stays under about 6. */
        const val STRONG = 13f
        const val TURNS = 4
        const val WITHIN_MS = 1000L
        const val APART_MS = 40L

        /** One shake, one change: the hand is still moving after it. */
        const val QUIET_MS = 1500L
    }
}
