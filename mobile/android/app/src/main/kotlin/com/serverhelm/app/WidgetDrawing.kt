package com.serverhelm.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Draws a widget from the values of lib/home_widgets/widget_views.dart. Colours are in the
 * layouts and the drawables, so the home screen picks those of its own light or dark theme.
 */
class WidgetDrawing(private val context: Context, private val id: Int, private val kind: WidgetKind) {
    fun draw(view: JSONObject?, time: Long, isSignedOut: Boolean): RemoteViews =
        when {
            isSignedOut ->
                message(
                    R.drawable.widget_sign_out,
                    context.getString(R.string.widget_sign_in),
                    context.getString(R.string.widget_sign_in_text),
                    open(""),
                )
            // A tap tries again.
            view == null ->
                message(R.drawable.widget_clock, context.getString(R.string.widget_loading), "", refresh())
            else ->
                when (view.getString("type")) {
                    "alerts" -> alerts(view, time)
                    "services" -> services(view, time)
                    "server" -> server(view, time)
                    else ->
                        message(
                            icon(view.getString("icon")),
                            view.getString("title"),
                            view.getString("text"),
                            open(view.getString("target")),
                        )
                }
        }

    private fun views(layout: Int) = RemoteViews(context.packageName, layout)

    private fun message(icon: Int, title: String, text: String, onTap: PendingIntent): RemoteViews {
        if (kind == WidgetKind.ALERTS) {
            return views(R.layout.widget_alerts).apply {
                setViewVisibility(R.id.widget_count, View.GONE)
                setViewVisibility(R.id.widget_age, View.GONE)
                setViewVisibility(R.id.widget_refresh, View.GONE)
                setViewVisibility(R.id.widget_icon, View.VISIBLE)
                setImageViewResource(R.id.widget_icon, icon)
                setInt(R.id.widget_icon, "setBackgroundResource", 0)
                texts(title, text)
                setOnClickPendingIntent(android.R.id.background, onTap)
            }
        }
        return views(R.layout.widget_message).apply {
            setImageViewResource(R.id.widget_icon, icon)
            texts(title, text)
            setOnClickPendingIntent(android.R.id.background, onTap)
        }
    }

    private fun RemoteViews.texts(title: String, text: String) {
        setTextViewText(R.id.widget_title, title)
        setTextViewText(R.id.widget_text, text)
        setViewVisibility(R.id.widget_text, if (text.isEmpty()) View.GONE else View.VISIBLE)
    }

    private fun RemoteViews.age(time: Long) {
        // The message before may have hidden them: Android draws into the same views again.
        setViewVisibility(R.id.widget_age, View.VISIBLE)
        setViewVisibility(R.id.widget_refresh, View.VISIBLE)
        setTextViewText(R.id.widget_age, clock(time))
        setOnClickPendingIntent(R.id.widget_refresh, refresh())
    }

    private fun alerts(view: JSONObject, time: Long) =
        views(R.layout.widget_alerts).apply {
            val count = view.getString("count")
            setViewVisibility(R.id.widget_count, if (count.isEmpty()) View.GONE else View.VISIBLE)
            setViewVisibility(R.id.widget_icon, if (count.isEmpty()) View.VISIBLE else View.GONE)
            setTextViewText(R.id.widget_count, count)
            setContentDescription(R.id.widget_count, context.getString(R.string.widget_open_alerts, count))
            setImageViewResource(R.id.widget_icon, R.drawable.widget_success)
            setInt(R.id.widget_icon, "setBackgroundResource", R.drawable.widget_badge_success)
            texts(view.getString("title"), view.getString("text"))
            age(time)
            setOnClickPendingIntent(android.R.id.background, open(view.getString("target")))
        }

    private fun services(view: JSONObject, time: Long): RemoteViews {
        val rows = view.getJSONArray("rows")
        val tallHeight = TALL_HEADER + rows.length() * TALL_ROW
        return sized(
            Sized(MIN_SIZE, MIN_SIZE, servicesInPairs(view, rows, time)),
            Sized(MIN_SIZE, tallHeight, servicesInList(view, rows, time)),
        )
    }

    /** One below the other. They share the height, so a big widget has no hole. */
    private fun servicesInList(view: JSONObject, rows: JSONArray, time: Long) =
        views(R.layout.widget_services_tall).apply {
            setTextViewText(R.id.widget_title, view.getString("title"))
            age(time)
            removeAllViews(R.id.widget_row_1)
            for (i in 0 until rows.length()) {
                val row = service(R.layout.widget_service_tall, view.getString("server_id"), rows.getJSONObject(i))
                addView(R.id.widget_row_1, row)
            }
            setOnClickPendingIntent(android.R.id.background, open(view.getString("target")))
        }

    private fun servicesInPairs(view: JSONObject, rows: JSONArray, time: Long): RemoteViews {
        val isShort = rows.length() <= 2
        return views(if (isShort) R.layout.widget_services_short else R.layout.widget_services).apply {
            setTextViewText(R.id.widget_title, view.getString("title"))
            age(time)
            removeAllViews(R.id.widget_row_1)
            if (!isShort) removeAllViews(R.id.widget_row_2)
            for (i in 0 until rows.length()) {
                val line = if (i < 2) R.id.widget_row_1 else R.id.widget_row_2
                addView(line, service(R.layout.widget_service, view.getString("server_id"), rows.getJSONObject(i)))
            }
            setOnClickPendingIntent(android.R.id.background, open(view.getString("target")))
        }
    }

    private fun service(layout: Int, serverId: String, row: JSONObject) =
        views(layout).apply {
            val name = row.getString("name")
            setImageViewResource(R.id.widget_icon, icon(row.getString("icon")))
            texts(name, row.getString("label"))
            val canStart = row.getBoolean("can_start")
            setViewVisibility(R.id.widget_start, if (canStart) View.VISIBLE else View.GONE)
            if (canStart) {
                setContentDescription(R.id.widget_start, context.getString(R.string.widget_start, name))
                setOnClickPendingIntent(R.id.widget_start, start(serverId, row.getString("id")))
            }
            setOnClickPendingIntent(R.id.widget_tile, open(row.getString("target")))
        }

    private class Sized(val width: Float, val height: Float, val views: RemoteViews)

    /**
     * The widget is drawn for every size, so a resize needs no new values. Android takes the
     * one that fits best; before version 12 it is the last one that fits.
     */
    private fun sized(vararg sizes: Sized): RemoteViews {
        // Large text needs more height.
        val scale = maxOf(1f, context.resources.configuration.fontScale)
        fun Sized.minHeight() = if (height > WIDE_HEIGHT) height * scale else height
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return RemoteViews(sizes.associate { SizeF(it.width, it.minHeight()) to it.views })
        }
        val options = AppWidgetManager.getInstance(context).getAppWidgetOptions(id)
        val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
        val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
        return (sizes.lastOrNull { width >= it.width && height >= it.minHeight() } ?: sizes.first()).views
    }

    private fun server(view: JSONObject, time: Long): RemoteViews =
        sized(
            Sized(MIN_SIZE, MIN_SIZE, server(R.layout.widget_server, view, time)),
            Sized(WIDE_WIDTH, WIDE_HEIGHT, server(R.layout.widget_server_wide, view, time)),
            Sized(TALL_WIDTH, TALL_HEIGHT, server(R.layout.widget_server_tall, view, time, isNarrow = true)),
            // Android takes the nearest size, which would be the wide one without this.
            Sized(WIDE_WIDTH, TALL_HEIGHT, server(R.layout.widget_server_tall, view, time)),
        )

    private fun server(layout: Int, view: JSONObject, time: Long, isNarrow: Boolean = false) =
        views(layout).apply {
            val status = view.getString("status")
            setImageViewResource(R.id.widget_icon, icon(view.getString("icon")))
            // Very large text needs the room of the status, which the icon shows too.
            val isLarge = context.resources.configuration.fontScale > 1.5f
            val text =
                when {
                    // The time moves here, so the name has more room.
                    isNarrow -> "$status, ${clock(time)}"
                    layout != R.layout.widget_server -> view.getString("detail")
                    isLarge -> ""
                    else -> status
                }
            texts(view.getString("title"), text)
            // Not twice.
            setContentDescription(R.id.widget_icon, if (text.startsWith(status)) "" else status)
            val meters = view.getJSONArray("meters")
            for (i in 0 until meters.length()) meter(METERS[i], meters.getJSONObject(i), isRing = layout == R.layout.widget_server_wide)
            if (layout == R.layout.widget_server_tall) facts(view.optJSONArray("facts"))
            age(time)
            if (isNarrow) {
                setViewVisibility(R.id.widget_age, View.GONE)
                // Only as much as the refresh icon needs.
                val end = (18 * context.resources.displayMetrics.density).toInt()
                for (line in listOf(R.id.widget_title, R.id.widget_text)) setViewPadding(line, 0, 0, end, 0)
            }
            setOnClickPendingIntent(android.R.id.background, open(view.getString("target")))
        }

    /** [facts] is missing in values that were stored before version 1.3.0. */
    private fun RemoteViews.facts(facts: JSONArray?) {
        removeAllViews(R.id.widget_facts)
        for (i in 0 until (facts?.length() ?: 0)) {
            val fact = facts!!.getJSONObject(i)
            val row = views(R.layout.widget_fact).apply { texts(fact.getString("label"), fact.getString("value")) }
            addView(R.id.widget_facts, row)
        }
    }

    private fun RemoteViews.meter(ids: Meter, meter: JSONObject, isRing: Boolean) {
        setTextViewText(ids.label, meter.getString("label"))
        setTextViewText(ids.value, meter.getString("value"))
        // A ring is open at the bottom: it ends after three quarters.
        val share = if (isRing) 3 else 4
        for ((level, bar) in ids.bars) {
            val isShown = level == meter.getString("level")
            setViewVisibility(bar, if (isShown) View.VISIBLE else View.GONE)
            setProgressBar(bar, 400, meter.getInt("percent") * share, false)
        }
    }

    private fun clock(time: Long): String {
        val (then, now) = List(2) { Calendar.getInstance() }
        then.timeInMillis = time
        val isToday =
            then[Calendar.YEAR] == now[Calendar.YEAR] &&
                then[Calendar.DAY_OF_YEAR] == now[Calendar.DAY_OF_YEAR]
        val pattern = if (isToday) "HH:mm" else "d MMM"
        return SimpleDateFormat(pattern, Locale.forLanguageTag("tr")).format(Date(time))
    }

    private fun icon(name: String) =
        when (name) {
            "success" -> R.drawable.widget_success
            "warning" -> R.drawable.widget_warning
            "offline" -> R.drawable.widget_offline
            "clock" -> R.drawable.widget_clock
            "stop" -> R.drawable.widget_stop
            "restart" -> R.drawable.widget_restart
            "missing" -> R.drawable.widget_missing
            "lock" -> R.drawable.widget_lock
            else -> R.drawable.widget_info
        }

    // The identifier tells two intents apart, which extras do not.

    private fun open(target: String): PendingIntent =
        PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java)
                .setAction(ACTION_OPEN)
                .setIdentifier(target)
                .putExtra(TARGET, target)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            FLAGS,
        )

    private fun refresh(): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WidgetTaps::class.java).setAction(WidgetTaps.REFRESH),
            FLAGS,
        )

    private fun start(serverId: String, serviceId: String): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WidgetTaps::class.java)
                .setAction(WidgetTaps.START)
                .setIdentifier(serviceId)
                .putExtra(WidgetTaps.SERVER_ID, serverId)
                .putExtra(WidgetTaps.SERVICE_ID, serviceId),
            FLAGS,
        )

    private class Meter(val label: Int, val value: Int, normal: Int, warning: Int, error: Int) {
        val bars = mapOf("normal" to normal, "warning" to warning, "error" to error)
    }

    companion object {
        const val TARGET = "com.serverhelm.app.WIDGET_TARGET"
        private const val ACTION_OPEN = "com.serverhelm.app.OPEN_WIDGET"
        private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

        private const val MIN_SIZE = 100f
        private const val WIDE_WIDTH = 250f
        private const val WIDE_HEIGHT = 140f
        private const val TALL_WIDTH = 150f
        private const val TALL_HEIGHT = 290f

        // Of the list of services: the header with the padding, and a row with its gap.
        private const val TALL_HEADER = 48f
        private const val TALL_ROW = 64f

        private val METERS =
            listOf(
                Meter(
                    R.id.widget_label_1,
                    R.id.widget_value_1,
                    R.id.widget_normal_1,
                    R.id.widget_warning_1,
                    R.id.widget_error_1,
                ),
                Meter(
                    R.id.widget_label_2,
                    R.id.widget_value_2,
                    R.id.widget_normal_2,
                    R.id.widget_warning_2,
                    R.id.widget_error_2,
                ),
                Meter(
                    R.id.widget_label_3,
                    R.id.widget_value_3,
                    R.id.widget_normal_3,
                    R.id.widget_warning_3,
                    R.id.widget_error_3,
                ),
            )
    }
}
