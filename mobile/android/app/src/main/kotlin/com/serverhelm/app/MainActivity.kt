package com.serverhelm.app

import android.content.ActivityNotFoundException
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
    }

    /** The manifest lists this intent under `queries`. Without that Android 11 and later hide the apps. */
    private fun isEmailAppAvailable(): Boolean {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_APP_EMAIL)
        return intent.resolveActivity(packageManager) != null
    }

    /** Opens the inbox like the launcher does: an app that is already running comes back as it was. */
    private fun openEmailApp(): Boolean {
        val intent =
            Intent
                .makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_EMAIL)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
