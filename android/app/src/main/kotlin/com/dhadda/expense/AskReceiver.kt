package com.dhadda.expense

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import org.json.JSONObject

/** Keeps the process up for a broadcast's work: call the answer when done. */
fun BroadcastReceiver.PendingResult.finisher(): () -> Unit {
    var finished = false
    val main = Handler(Looper.getMainLooper())
    val finish = Runnable {
        if (!finished) {
            finished = true
            finish()
        }
    }
    // Android gives a broadcast about ten seconds.
    main.postDelayed(finish, 9_000)
    return { main.post(finish) }
}

/** A button on a payment's notification that needs no screen. */
class AskReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val job = intent.getStringExtra(AskNotification.EXTRA_JOB) ?: return
        val done = goAsync().finisher()
        try {
            AskWorker.submit(context, JSONObject(job)) { done() }
        } catch (_: Exception) {
            done()
        }
    }
}
