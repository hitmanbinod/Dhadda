package com.dhadda.expense

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Opens the phone's mail app on a new message. Nothing is sent from here: the
 * owner sees the text and sends it, or not. Dart side: lib/contact.dart.
 */
class ContactBridge(private val activity: Activity) {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "expense/contact").setMethodCallHandler { call, result ->
            when (call.method) {
                "phone" -> result.success(
                    mapOf(
                        "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
                        "android" to Build.VERSION.RELEASE,
                    ),
                )
                "email" -> result.success(
                    email(
                        call.argument<String>("to").orEmpty(),
                        call.argument<String>("subject").orEmpty(),
                        call.argument<String>("body").orEmpty(),
                    ),
                )
                else -> result.notImplemented()
            }
        }
    }

    /** False when the phone has no mail app. */
    private fun email(to: String, subject: String, body: String): Boolean {
        // In the address itself: some mail apps ignore the extras of SENDTO.
        val uri = "mailto:${Uri.encode(to, "@")}" +
            "?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}"
        return try {
            activity.startActivity(Intent(Intent.ACTION_SENDTO, Uri.parse(uri)))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
