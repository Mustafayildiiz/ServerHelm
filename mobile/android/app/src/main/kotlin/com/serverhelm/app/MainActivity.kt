package com.serverhelm.app

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    /** Waits for the answer to the camera question. */
    private var cameraRequest: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // See lib/services/email_app.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serverhelm/email_app")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAvailable" -> result.success(isEmailAppAvailable())
                    "open" -> result.success(openEmailApp())
                    else -> result.notImplemented()
                }
            }
        // See lib/services/qr_scanner.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serverhelm/camera")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAllowed" -> result.success(isCameraAllowed())
                    "askPermission" -> askForCamera(result)
                    "openSettings" -> result.success(openAppSettings())
                    else -> result.notImplemented()
                }
            }
        // See lib/services/share_sheet.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serverhelm/share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "open" -> result.success(share(call.arguments as String))
                    else -> result.notImplemented()
                }
            }
    }

    /** The text may hold an invite code, so it must not be logged. */
    private fun share(text: String): Boolean =
        open(
            Intent.createChooser(
                Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text),
                null,
            ),
        )

    /** The manifest lists this intent under `queries`. Without that Android 11 and later hide the apps. */
    private fun isEmailAppAvailable(): Boolean {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_EMAIL)
        return intent.resolveActivity(packageManager) != null
    }

    /** Opens the inbox like the launcher does: an app that is already running comes back as it was. */
    private fun openEmailApp(): Boolean =
        open(
            Intent
                .makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_EMAIL)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )

    private fun isCameraAllowed(): Boolean =
        checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    /** Android answers at once when the user has already decided. */
    private fun askForCamera(result: MethodChannel.Result) {
        cameraRequest?.success(isCameraAllowed())
        cameraRequest = result
        requestPermissions(arrayOf(Manifest.permission.CAMERA), CAMERA_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != CAMERA_REQUEST) return
        cameraRequest?.success(isCameraAllowed())
        cameraRequest = null
    }

    private fun openAppSettings(): Boolean =
        open(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null),
            ),
        )

    private fun open(intent: Intent): Boolean =
        try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }

    private companion object {
        const val CAMERA_REQUEST = 1
    }
}
