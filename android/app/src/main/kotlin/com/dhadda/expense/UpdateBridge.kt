package com.dhadda.expense

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

/**
 * Hands a downloaded update to Android's own installer. Dart downloads and
 * checks the file; Android asks the user and refuses any other signing key.
 *
 * On only in builds whose manifest asks for REQUEST_INSTALL_PACKAGES (see
 * dhaddaUpdater in build.gradle.kts): Google Play does not allow it, and
 * F-Droid updates its own copies.
 */
class UpdateBridge(private val activity: Activity) {
    private val folder get() = File(activity.cacheDir, "update")

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "expense/update").setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            when (call.method) {
                "setup" -> result.success(
                    if (enabled()) {
                        mapOf(
                            "abis" to Build.SUPPORTED_ABIS.toList(),
                            "folder" to folder.path,
                        )
                    } else {
                        null
                    },
                )
                // Reading a 30 MB package takes a moment: not on the UI thread.
                "verify" -> thread(name = "update-verify") {
                    val ok = path != null && isNewerDhadda(File(path))
                    activity.runOnUiThread { result.success(ok) }
                }
                "canInstall" -> result.success(canInstall())
                "openPermission" -> result.success(openPermission())
                "install" -> result.success(path != null && install(File(path)))
                else -> result.notImplemented()
            }
        }
    }

    private fun enabled(): Boolean {
        val own = packageInfo(PackageManager.GET_PERMISSIONS)
        val declared = own.requestedPermissions
            ?.contains(Manifest.permission.REQUEST_INSTALL_PACKAGES) == true
        return declared && installer() !in STORES
    }

    private fun installer(): String? = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.packageManager
                .getInstallSourceInfo(activity.packageName).installingPackageName
        } else {
            @Suppress("DEPRECATION")
            activity.packageManager.getInstallerPackageName(activity.packageName)
        }
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    private fun packageInfo(flags: Int): PackageInfo =
        activity.packageManager.getPackageInfo(activity.packageName, flags)

    /**
     * The same app, a higher build, the same key. Android checks all of this
     * again when it installs; checking first keeps a file it would refuse from
     * ever being offered.
     */
    private fun isNewerDhadda(file: File): Boolean {
        if (file.parentFile?.canonicalFile != folder.canonicalFile) return false
        val flags = signatureFlags()
        val update = activity.packageManager
            .getPackageArchiveInfo(file.path, flags) ?: return false
        val own = packageInfo(flags)
        if (update.packageName != own.packageName) return false
        if (PackageInfoCompat.getLongVersionCode(update) <=
            PackageInfoCompat.getLongVersionCode(own)
        ) {
            return false
        }
        // Some Android versions do not report a file's signature; the
        // installer still checks it.
        val theirs = signers(update)
        return theirs.isEmpty() || theirs == signers(own)
    }

    private fun signatureFlags(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }

    private fun signers(info: PackageInfo): Set<String> {
        val found = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.signingInfo?.apkContentsSigners
        } else {
            @Suppress("DEPRECATION")
            info.signatures
        }
        return found?.map { it.toCharsString() }?.toSet() ?: emptySet()
    }

    /** Before Android 8 the installer asks by itself. */
    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            activity.packageManager.canRequestPackageInstalls()

    private fun openPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return true
        return open(
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}"),
            ),
        )
    }

    private fun install(file: File): Boolean {
        if (!isNewerDhadda(file)) return false
        val uri = FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.fileprovider",
            file,
        )
        return open(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
        )
    }

    private fun open(intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    private companion object {
        /** A copy from one of these is updated by it. */
        val STORES = setOf("com.android.vending", "org.fdroid.fdroid")
    }
}
