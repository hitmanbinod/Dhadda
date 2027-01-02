package com.dhadda.expense

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Tells Dart about a shake, or the phone laid face down, between "start" and
 * "stop" only: Dart stops it whenever an unlocked Dhadda is not in front. The
 * sensor needs no permission and nothing it says is kept. Readings never reach
 * Dart, only the two events. Dart side: lib/phone_motion.dart.
 */
class MotionBridge(private val context: Context) : SensorEventListener {
    private val sensors by lazy {
        context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    }
    private val sensor: Sensor? by lazy {
        sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    }
    private val shake = ShakeDetector()
    private val faceDown = FaceDownDetector()
    private var channel: MethodChannel? = null
    private var on = false
    private var wantsShake = false
    private var wantsFaceDown = false

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "expense/motion").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "supported" -> result.success(sensor != null)
                    "start" -> {
                        start(
                            call.argument<Boolean>("shake") == true,
                            call.argument<Boolean>("faceDown") == true,
                        )
                        result.success(null)
                    }
                    "stop" -> {
                        stop()
                        result.success(null)
                    }
                    "buzz" -> {
                        buzz()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun start(shakes: Boolean, turns: Boolean) {
        stop()
        val accelerometer = sensor ?: return
        wantsShake = shakes
        wantsFaceDown = turns
        shake.reset()
        faceDown.reset()
        // Lying still can be told from far fewer readings than a shake.
        on = sensors.registerListener(
            this,
            accelerometer,
            if (shakes) SensorManager.SENSOR_DELAY_GAME else SensorManager.SENSOR_DELAY_UI,
        )
    }

    fun stop() {
        if (on) sensors.unregisterListener(this)
        on = false
    }

    /** Long enough to be felt by a hand that is still moving. */
    private fun buzz() {
        val motor = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        } ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            motor.vibrate(
                VibrationEffect.createOneShot(BUZZ_MS, VibrationEffect.DEFAULT_AMPLITUDE),
            )
        } else {
            @Suppress("DEPRECATION")
            motor.vibrate(BUZZ_MS)
        }
    }

    override fun onSensorChanged(event: SensorEvent) {
        val v = event.values
        val ms = event.timestamp / 1_000_000
        if (wantsShake && shake.add(v[0], v[1], v[2], ms)) {
            channel?.invokeMethod("shake", null)
        }
        if (wantsFaceDown && faceDown.add(v[0], v[1], v[2], ms)) {
            channel?.invokeMethod("faceDown", null)
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    private companion object {
        const val BUZZ_MS = 70L
    }
}
