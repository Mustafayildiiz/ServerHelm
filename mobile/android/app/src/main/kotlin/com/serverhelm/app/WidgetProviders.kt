package com.serverhelm.app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import java.util.UUID

/** Android asks for a drawing when a widget is added, and after a restart or an update. */
abstract class HomeWidget(private val kind: WidgetKind) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { HomeWidgets.draw(context, it, kind) }
        WidgetWork.schedule(context)
        WidgetWork.request(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) = HomeWidgets.draw(context, id, kind)

    override fun onDeleted(context: Context, ids: IntArray) = HomeWidgets.forget(context, ids)

    /** The last one of this kind was removed. */
    override fun onDisabled(context: Context) {
        if (!HomeWidgets.exist(context)) WidgetWork.cancel(context)
    }
}

class AlertsWidget : HomeWidget(WidgetKind.ALERTS)

class ServicesWidget : HomeWidget(WidgetKind.SERVICES)

class ServerWidget : HomeWidget(WidgetKind.SERVER)

/** The buttons on the widgets. No other app can send these. */
class WidgetTaps : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == START) {
            val start =
                WidgetStart(
                    intent.getStringExtra(SERVER_ID) ?: return,
                    intent.getStringExtra(SERVICE_ID) ?: return,
                    UUID.randomUUID().toString(),
                )
            if (!HomeWidgets.beginStart(context, start)) return
        }
        WidgetWork.request(context)
    }

    companion object {
        const val REFRESH = "com.serverhelm.app.REFRESH_WIDGETS"
        const val START = "com.serverhelm.app.START_SERVICE"
        const val SERVER_ID = "server_id"
        const val SERVICE_ID = "service_id"
    }
}
