package com.serverhelm.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder

/**
 * Keeps the connection of an open terminal while another app is in front. Without it, Android
 * takes the network away after a few seconds. The app ends the terminal and this service
 * after two minutes (lib/providers/terminal_provider.dart); Android allows three.
 */
class TerminalService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(
                CHANNEL,
                getString(R.string.terminal_channel),
                NotificationManager.IMPORTANCE_LOW,
            ),
        )
        val open =
            PendingIntent.getActivity(
                this,
                0,
                // As from the launcher: the app comes back as it was.
                packageManager.getLaunchIntentForPackage(packageName)!!,
                PendingIntent.FLAG_IMMUTABLE,
            )
        val notification =
            Notification
                .Builder(this, CHANNEL)
                .setSmallIcon(R.drawable.ic_notification)
                .setContentTitle(getString(R.string.terminal_open))
                .setContentText(getString(R.string.terminal_open_text))
                .setContentIntent(open)
                .build()
        try {
            startForeground(NOTIFICATION, notification)
        } catch (_: IllegalStateException) {
            // Android does not allow it now. The connection may be lost, nothing else.
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onTimeout(startId: Int) = stopSelf()

    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    companion object {
        private const val CHANNEL = "terminal"
        private const val NOTIFICATION = 31

        /** Not `startForegroundService`: that one crashes the app when it is stopped at once. */
        fun set(
            context: Context,
            isOn: Boolean,
        ) {
            val service = Intent(context, TerminalService::class.java)
            try {
                if (isOn) context.startService(service) else context.stopService(service)
            } catch (_: IllegalStateException) {
                // The app is in the background for too long already.
            }
        }
    }
}
