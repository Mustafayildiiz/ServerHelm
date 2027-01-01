package com.serverhelm.app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/** The kinds of widgets. The names are those of lib/home_widgets/home_widgets.dart. */
enum class WidgetKind(val provider: Class<*>) {
    ALERTS(AlertsWidget::class.java),
    SERVICES(ServicesWidget::class.java),
    SERVER(ServerWidget::class.java),
    ;

    companion object {
        fun of(context: Context, id: Int): WidgetKind? {
            val provider = AppWidgetManager.getInstance(context).getAppWidgetInfo(id)?.provider
            return entries.firstOrNull {
                provider?.packageName == context.packageName && provider.className == it.provider.name
            }
        }
    }
}

/** A tap on "Başlat" whose command has not ended yet. */
class WidgetStart(val serverId: String, val serviceId: String, val key: String)

/**
 * The widgets on the home screen: what was chosen for them and what they show. Dart loads the
 * values (lib/home_widgets), this side keeps and draws them. Everything runs on the main thread.
 */
object HomeWidgets {
    private const val FILE = "home_widgets"
    private const val CHOICE = "choice_"
    private const val VIEW = "view_"
    private const val TIME = "time_"
    private const val START = "start_"
    private const val FAILED = "failed_"

    /** The sign-in that the values belong to, and the last one that has ended. */
    private const val OWNER = "owner"
    private const val ENDED = "ended"
    private const val SIGNED_OUT = "signed_out"

    /** A start that nobody reports back is forgotten after this time. */
    private const val START_LIFETIME = 3 * 60_000L

    /** Where the tap that opened the app leads to. */
    private var target: String? = null

    private fun store(context: Context) = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun ids(context: Context, kind: WidgetKind): IntArray =
        AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, kind.provider))

    fun exist(context: Context) = WidgetKind.entries.any { ids(context, it).isNotEmpty() }

    fun drawAll(context: Context) =
        WidgetKind.entries.forEach { kind -> ids(context, kind).forEach { draw(context, it, kind) } }

    fun draw(context: Context, id: Int, kind: WidgetKind) {
        val store = store(context)
        val view = store.getString(VIEW + id, null)?.let(::JSONObject)
        view?.optJSONArray("rows")?.let { rows ->
            for (i in 0 until rows.length()) markStart(context, rows.getJSONObject(i))
        }
        val views =
            WidgetDrawing(context, id, kind).draw(
                view,
                store.getLong(TIME + id, 0),
                store.getBoolean(SIGNED_OUT, false),
            )
        AppWidgetManager.getInstance(context).updateAppWidget(id, views)
    }

    /** What has happened to a service since its values were loaded. */
    private fun markStart(context: Context, row: JSONObject) {
        val id = row.getString("id")
        if (startOf(context, id) != null) {
            row
                .put("label", context.getString(R.string.widget_starting))
                .put("icon", "clock")
                .put("can_start", false)
        } else if (store(context).contains(FAILED + id)) {
            row.put("label", context.getString(R.string.widget_start_failed))
        }
    }

    private fun startOf(context: Context, serviceId: String): WidgetStart? {
        val start = JSONObject(store(context).getString(START + serviceId, null) ?: return null)
        val age = System.currentTimeMillis() - start.getLong("at")
        if (age !in 0..START_LIFETIME) return null
        return WidgetStart(start.getString("server_id"), serviceId, start.getString("key"))
    }

    fun starts(context: Context): List<WidgetStart> =
        store(context).all.keys
            .filter { it.startsWith(START) }
            .mapNotNull { startOf(context, it.removePrefix(START)) }

    /** Returns false for the second tap on the same service. The key is stored before it is used. */
    fun beginStart(context: Context, start: WidgetStart): Boolean {
        if (startOf(context, start.serviceId) != null) return false
        val value =
            JSONObject()
                .put("server_id", start.serverId)
                .put("key", start.key)
                .put("at", System.currentTimeMillis())
        val isStored =
            store(context)
                .edit()
                .putString(START + start.serviceId, value.toString())
                .remove(FAILED + start.serviceId)
                .commit()
        drawAll(context)
        return isStored
    }

    private fun endStart(context: Context, serviceId: String, hasFailed: Boolean) {
        store(context)
            .edit()
            .remove(START + serviceId)
            .apply { if (hasFailed) putBoolean(FAILED + serviceId, true) }
            .apply()
        drawAll(context)
    }

    private fun list(context: Context): List<Map<String, Any?>> =
        WidgetKind.entries.flatMap { kind -> ids(context, kind).map { describe(context, it, kind) } }

    private fun describe(context: Context, id: Int, kind: WidgetKind): Map<String, Any?> {
        val choice = store(context).getString(CHOICE + id, null)?.let(::JSONObject)
        val services = choice?.optJSONArray("services") ?: JSONArray()
        return mapOf(
            "id" to id,
            "kind" to kind.name.lowercase(),
            "server_id" to choice?.getString("server_id"),
            "services" to
                List(services.length()) { i ->
                    val service = services.getJSONObject(i)
                    mapOf("id" to service.getString("id"), "name" to service.getString("name"))
                },
        )
    }

    private fun save(context: Context, signInId: String, views: Map<Int, String>) {
        val store = store(context)
        // A job that outlived its session.
        if (store.getString(ENDED, null) == signInId) return
        val edit = store.edit().putString(OWNER, signInId).putBoolean(SIGNED_OUT, false)
        store.all.keys.filter { it.startsWith(FAILED) }.forEach(edit::remove)
        for ((id, view) in views) {
            if (WidgetKind.of(context, id) == null) continue
            edit.putString(VIEW + id, view).putLong(TIME + id, System.currentTimeMillis())
        }
        edit.apply()
        drawAll(context)
    }

    /** Without [signInId] nobody is signed in. Otherwise a newer sign-in keeps its values. */
    private fun clear(context: Context, signInId: String?) {
        val store = store(context)
        val edit = store.edit()
        if (signInId != null) edit.putString(ENDED, signInId)
        val owner = store.getString(OWNER, null)
        if (signInId == null || owner == null || owner == signInId) {
            edit.remove(OWNER).putBoolean(SIGNED_OUT, true)
            for ((key, value) in store.all) {
                when {
                    listOf(VIEW, TIME, START, FAILED).any(key::startsWith) -> edit.remove(key)
                    key.startsWith(CHOICE) -> edit.putString(key, withoutNames(value as String))
                }
            }
        }
        edit.apply()
        drawAll(context)
    }

    private fun withoutNames(choice: String): String {
        val json = JSONObject(choice)
        val services = json.getJSONArray("services")
        for (i in 0 until services.length()) services.getJSONObject(i).put("name", "-")
        return json.toString()
    }

    fun forget(context: Context, ids: IntArray) {
        val edit = store(context).edit()
        for (id in ids) listOf(CHOICE, VIEW, TIME).forEach { edit.remove(it + id) }
        edit.apply()
    }

    /** Called with every intent that opens the app. */
    fun takeIntent(intent: Intent) {
        target = intent.getStringExtra(WidgetDrawing.TARGET) ?: return
        intent.removeExtra(WidgetDrawing.TARGET)
        WidgetWork.openInApp()
    }

    /** See lib/home_widgets/home_widgets.dart. [settings] is set in the engine of that screen. */
    fun register(context: Context, engine: FlutterEngine, settings: WidgetSettingsActivity? = null) {
        val app = context.applicationContext
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "serverhelm/widgets")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    WidgetWork.ready(app, engine, channel)
                    result.success(null)
                }
                "request" -> {
                    if (exist(app)) WidgetWork.request(app)
                    result.success(null)
                }
                "list" -> result.success(list(app))
                "save" -> {
                    save(app, call.argument<String>("sign_in_id")!!, call.argument("views")!!)
                    result.success(null)
                }
                "clear" -> {
                    clear(app, call.arguments as String?)
                    result.success(null)
                }
                "endStart" -> {
                    endStart(app, call.argument<String>("service_id")!!, call.argument("failed")!!)
                    result.success(null)
                }
                "takeTarget" -> {
                    result.success(target)
                    target = null
                }
                else -> if (settings == null) result.notImplemented() else edit(settings, call, result)
            }
        }
    }

    private fun edit(activity: WidgetSettingsActivity, call: MethodCall, result: MethodChannel.Result) {
        val id = activity.widgetId
        when (call.method) {
            "edited" -> {
                val kind = WidgetKind.of(activity, id)
                result.success(kind?.let { describe(activity, id, it) })
            }
            "choose" -> {
                val app = activity.applicationContext
                store(app)
                    .edit()
                    .putString(CHOICE + id, JSONObject(call.arguments as Map<*, *>).toString())
                    .remove(VIEW + id)
                    .remove(TIME + id)
                    .apply()
                result.success(null)
                activity.close(isChosen = true)
                WidgetKind.of(app, id)?.let { draw(app, id, it) }
                WidgetWork.schedule(app)
                WidgetWork.request(app)
            }
            "cancel" -> {
                result.success(null)
                activity.close(isChosen = false)
            }
            "openApp" -> {
                result.success(null)
                activity.openApp()
            }
            else -> result.notImplemented()
        }
    }
}
