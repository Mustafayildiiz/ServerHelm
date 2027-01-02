package com.serverhelm.app

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Chooses what a widget shows, see lib/home_widgets/widget_settings_screen.dart. It has an engine
 * of its own: the app keeps its page. Android removes a new widget unless the result is OK.
 */
class WidgetSettingsActivity : FlutterActivity() {
    val widgetId: Int
        get() =
            intent.getIntExtra(
                AppWidgetManager.EXTRA_APPWIDGET_ID,
                AppWidgetManager.INVALID_APPWIDGET_ID,
            )

    override fun onCreate(savedInstanceState: Bundle?) {
        setResult(RESULT_CANCELED, answer())
        super.onCreate(savedInstanceState)
    }

    override fun getDartEntrypointFunctionName() = "widgetSettings"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        SessionLocks.register(flutterEngine)
        HomeWidgets.register(this, flutterEngine, settings = this)
    }

    fun close(isChosen: Boolean) {
        if (isChosen) setResult(RESULT_OK, answer())
        finish()
    }

    fun openApp() {
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
    }

    private fun answer() = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
}
