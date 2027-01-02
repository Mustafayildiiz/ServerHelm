package com.serverhelm.app

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    /** Waits for the answer to the camera question. */
    private var cameraRequest: MethodChannel.Result? = null

    /** Waits for the answer to the notification question. */
    private var notificationRequest: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Not again after a rotation or from the list of recent apps.
        if (savedInstanceState == null && intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) {
            HomeWidgets.takeIntent(intent)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // The app goes on with the same picture, so it must not fade out first.
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        useHighestRefreshRate()
        // Firebase shows a push in this channel while the app is not open. Creating it again
        // keeps what the user has changed in the settings of the phone.
        notificationManager.createNotificationChannel(
            NotificationChannel(ALERT_CHANNEL, "Uyarılar", NotificationManager.IMPORTANCE_HIGH),
        )
        notificationManager.createNotificationChannel(
            NotificationChannel(
                UPDATE_CHANNEL,
                "Uygulama güncellemeleri",
                NotificationManager.IMPORTANCE_LOW,
            ),
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        HomeWidgets.takeIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        SessionLocks.register(flutterEngine)
        HomeWidgets.register(this, flutterEngine)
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
        // See lib/services/notification_permission.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serverhelm/notifications")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAllowed" -> result.success(areAlertsAllowed())
                    "askPermission" -> askForNotifications(result)
                    "openSettings" -> result.success(openNotificationSettings())
                    else -> result.notImplemented()
                }
            }
        // See lib/services/download_page.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serverhelm/download")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "open" -> result.success(openDownload())
                    else -> result.notImplemented()
                }
            }
        // See lib/services/outside.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serverhelm/outside")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "open" -> result.success(openOutside(Uri.parse(call.arguments as String)))
                    "androidVersion" -> result.success(Build.VERSION.RELEASE)
                    else -> result.notImplemented()
                }
            }
        // See lib/services/secure_screen.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serverhelm/secure_screen")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "set" -> {
                        if (call.arguments as Boolean) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        // See lib/services/background_connection.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "serverhelm/background_connection")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "set" -> {
                        TerminalService.set(this, call.arguments as Boolean)
                        result.success(null)
                    }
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

    /**
     * Some phones keep an app at 60 Hz unless it asks for more. Only the modes with the current
     * resolution count, so the picture stays as sharp as the user has set it. The battery saver
     * and the display settings of the phone still win.
     */
    private fun useHighestRefreshRate() {
        val screen =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            } ?: return
        val current = screen.mode
        val fastest =
            screen.supportedModes
                .filter {
                    it.physicalWidth == current.physicalWidth &&
                        it.physicalHeight == current.physicalHeight
                }
                .maxByOrNull { it.refreshRate } ?: return
        window.attributes = window.attributes.apply { preferredDisplayModeId = fastest.modeId }
    }

    /** In the browser and not in the GitHub app, which may claim links to GitHub. */
    private fun openDownload(): Boolean {
        val page =
            Intent(Intent.ACTION_VIEW, Uri.parse(DOWNLOAD_ADDRESS))
                .addCategory(Intent.CATEGORY_BROWSABLE)
        val browser =
            Intent(page).apply {
                selector =
                    Intent(Intent.ACTION_VIEW, Uri.fromParts("https", "", null))
                        .addCategory(Intent.CATEGORY_BROWSABLE)
            }
        return open(browser) || open(page)
    }

    private fun openOutside(address: Uri): Boolean =
        when (address.scheme) {
            "https" -> open(Intent(Intent.ACTION_VIEW, address).addCategory(Intent.CATEGORY_BROWSABLE))
            // Only mail apps answer to this one.
            "mailto" -> open(Intent(Intent.ACTION_SENDTO, address))
            else -> false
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
        when (requestCode) {
            CAMERA_REQUEST -> {
                cameraRequest?.success(isCameraAllowed())
                cameraRequest = null
            }
            NOTIFICATION_REQUEST -> {
                notificationRequest?.success(areAlertsAllowed())
                notificationRequest = null
            }
        }
    }

    private val notificationManager: NotificationManager
        get() = getSystemService(NotificationManager::class.java)

    /** The user can turn off the whole app or only the channel. */
    private fun areAlertsAllowed(): Boolean =
        notificationManager.areNotificationsEnabled() &&
            notificationManager.getNotificationChannel(ALERT_CHANNEL)?.importance !=
            NotificationManager.IMPORTANCE_NONE

    /** Before Android 13 notifications are allowed without a question. */
    private fun askForNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(areAlertsAllowed())
            return
        }
        notificationRequest?.success(areAlertsAllowed())
        notificationRequest = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST)
    }

    private fun openNotificationSettings(): Boolean =
        open(
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
        )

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
        const val NOTIFICATION_REQUEST = 2

        /** The backend names it in every push (docs/11). */
        const val ALERT_CHANNEL = "alerts"

        /** The workflow release-apk names it (docs/12). */
        const val UPDATE_CHANNEL = "updates"

        const val DOWNLOAD_ADDRESS =
            "https://github.com/Mustafayildiiz/ServerHelm/releases/latest/download/ServerHelm.apk"
    }
}
