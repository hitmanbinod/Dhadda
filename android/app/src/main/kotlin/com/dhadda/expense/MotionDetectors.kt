package com.dhadda.expense

import kotlin.math.abs

/**
 * A shake is half a second in which two readings of three are hard ones: a knock, a
 * step or the phone being put down is over sooner. One shake counts once,
 * however long it lasts: the hand has to rest before the next one.
 *
 * Plain numbers in, no Android and nothing made per reading.
 */
class ShakeDetector {
    private val times = LongArray(SIZE)
    private val hard = BooleanArray(SIZE)
    private var next = 0
    private var count = 0
    private var hardCount = 0
    private var armed = true
    private var firedMs = 0L

    fun reset() {
        next = 0
        count = 0
        hardCount = 0
        armed = true
    }

    /** One reading in m/s², gravity included. True when it completes a shake. */
    fun add(x: Float, y: Float, z: Float, ms: Long): Boolean {
        if (count == SIZE) drop()
        val strong = x * x + y * y + z * z > HARD * HARD
        times[next] = ms
        hard[next] = strong
        next = (next + 1) % SIZE
        count++
        if (strong) hardCount++
        while (count > MIN_READINGS && ms - times[oldest()] > WINDOW_MS) drop()

        if (!armed) {
            armed = ms - firedMs >= REST_MS && hardCount * 4 < count
            return false
        }
        if (count < MIN_READINGS || ms - times[oldest()] < WINDOW_MS * 4 / 5) return false
        if (hardCount * 20 < count * 13) return false
        armed = false
        firedMs = ms
        return true
    }

    private fun oldest() = (next - count + SIZE) % SIZE

    private fun drop() {
        if (hard[oldest()]) hardCount--
        count--
    }

    companion object {
        /** At rest this is 9.8; a brisk walk peaks near 15, but only briefly. */
        private const val HARD = 13f
        private const val WINDOW_MS = 500L
        private const val MIN_READINGS = 6
        private const val REST_MS = 800L

        /** Half a second of the fastest sensors sent here. */
        private const val SIZE = 128
    }
}

/**
 * The phone turned over and laid down: it was not face down before, and now
 * lies flat on its screen, still for [STILL_MS]. A phone held over the face in
 * bed also points down, but a hand is never as still as a table.
 */
class FaceDownDetector {
    private var armed = false
    private var sinceMs = 0L
    private val low = FloatArray(3)
    private val high = FloatArray(3)

    fun reset() {
        armed = false
        sinceMs = 0L
    }

    /** One reading in m/s². True once each time it is laid down. */
    fun add(x: Float, y: Float, z: Float, ms: Long): Boolean {
        if (z > -5f) {
            armed = true
            sinceMs = 0L
            return false
        }
        if (!armed) return false
        if (z > -8.8f || abs(x) > 2f || abs(y) > 2f) {
            sinceMs = 0L
            return false
        }
        if (sinceMs == 0L || !still(0, x) || !still(1, y) || !still(2, z)) {
            sinceMs = ms
            start(0, x)
            start(1, y)
            start(2, z)
            return false
        }
        if (ms - sinceMs < STILL_MS) return false
        armed = false
        return true
    }

    private fun start(axis: Int, v: Float) {
        low[axis] = v
        high[axis] = v
    }

    private fun still(axis: Int, v: Float): Boolean {
        if (v < low[axis]) low[axis] = v
        if (v > high[axis]) high[axis] = v
        return high[axis] - low[axis] <= STILL
    }

    companion object {
        private const val STILL_MS = 800L

        /** The most a reading may wander, in m/s². */
        private const val STILL = 0.35f
    }
}
