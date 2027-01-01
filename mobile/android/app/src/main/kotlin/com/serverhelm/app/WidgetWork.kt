package com.serverhelm.app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.net.ConnectivityManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** Keeps the process running while the widgets are brought up to date. */
class WidgetJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        WidgetWork.run(this) { jobFinished(params, false) }
        return true
    }

    /**
     * The work goes on as long as the process does: a renewal of the session that is cut off
     * would sign the user out.
     */
    override fun onStopJob(params: JobParameters): Boolean = false
}

/**
 * Lets Dart load the values of the widgets and run "Başlat". The running app does it when there is
 * one, otherwise an engine without a screen. Everything runs on the main thread.
 */
object WidgetWork {
    private const val PERIODIC_JOB = 1
    private const val JOB_NOW = 2

    /** The shortest time that Android allows. */
    private const val INTERVAL = 15 * 60_000L

    /** Longer than a start is followed, with its requests. Counted from the last call. */
    private const val LIMIT = 150_000L
    private const val MORE_TIME = 5_000L

    private val handler = Handler(Looper.getMainLooper())
    private val giveUp = Runnable { giveUp() }

    /** The app, once it takes calls. */
    private var app: Worker? = null
    private var headless: FlutterEngine? = null

    /** Who does the work now. `null` when there is none, or while its engine starts. */
    private var worker: Worker? = null
    private var isRunning = false
    private var isUpdateWanted = false
    private val sent = mutableSetOf<String>()
    private var open = 0
    private val onFinished = mutableListOf<() -> Unit>()

    private class Worker(val engine: FlutterEngine, val channel: MethodChannel)

    private fun scheduler(context: Context) = context.getSystemService(JobScheduler::class.java)

    private fun job(context: Context, id: Int) =
        JobInfo.Builder(id, ComponentName(context, WidgetJob::class.java))

    /** Scheduling again would stop a job that is running. */
    fun schedule(context: Context) {
        if (scheduler(context).getPendingJob(PERIODIC_JOB) != null) return
        scheduler(context).schedule(job(context, PERIODIC_JOB).setPeriodic(INTERVAL).build())
    }

    fun cancel(context: Context) = scheduler(context).cancel(PERIODIC_JOB)

    /** After a tap. Without a network it fails at once, so that a start never comes hours later. */
    fun request(context: Context) {
        if (isRunning) {
            want(context)
            send(context)
            return
        }
        val job = job(context, JOB_NOW)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            job.setExpedited(true)
        } else {
            job.setOverrideDeadline(0)
        }
        scheduler(context).schedule(job.build())
    }

    fun run(context: Context, onFinished: () -> Unit) {
        if (!HomeWidgets.exist(context)) {
            cancel(context)
            onFinished()
            return
        }
        if (HomeWidgets.starts(context).isEmpty() && !isOnline(context)) {
            // The time of old values turns into a date.
            HomeWidgets.drawAll(context)
            onFinished()
            return
        }
        this.onFinished += onFinished
        want(context)
        if (isRunning) {
            send(context)
            return
        }
        isRunning = true
        giveUpAfter(LIMIT)
        begin(context)
    }

    private fun giveUpAfter(time: Long) {
        handler.removeCallbacks(giveUp)
        handler.postDelayed(giveUp, time)
    }

    private fun giveUp() {
        val engine = headless
        if (engine != null && SessionLocks.isRenewing(engine)) giveUpAfter(MORE_TIME) else finish()
    }

    private fun isOnline(context: Context) =
        context.getSystemService(ConnectivityManager::class.java).activeNetwork != null

    /** A start loads the values itself when it ends. */
    private fun want(context: Context) {
        if (HomeWidgets.starts(context).none { it.key !in sent }) isUpdateWanted = true
    }

    private fun begin(context: Context) {
        worker = app
        if (worker != null) return send(context)
        if (headless != null) return
        val engine = FlutterEngine(context.applicationContext)
        headless = engine
        SessionLocks.register(engine)
        HomeWidgets.register(context, engine)
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(
                FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                "widgetJob",
            ),
        )
    }

    /** [engine] takes calls from now on. */
    fun ready(context: Context, engine: FlutterEngine, channel: MethodChannel) {
        val ready = Worker(engine, channel)
        if (engine === headless) {
            worker = ready
            send(context)
            return
        }
        app = ready
        engine.addEngineLifecycleListener(
            object : FlutterEngine.EngineLifecycleListener {
                override fun onPreEngineRestart() = lose(context, engine)

                override fun onEngineWillDestroy() = lose(context, engine)
            },
        )
    }

    /** The app was closed. What it has not finished is done without it, with the same keys. */
    private fun lose(context: Context, engine: FlutterEngine) {
        if (app?.engine === engine) app = null
        if (worker?.engine !== engine) return
        worker = null
        if (!isRunning) return
        sent.clear()
        open = 0
        isUpdateWanted = true
        handler.post { if (isRunning && worker == null) begin(context) }
    }

    private fun send(context: Context) {
        val worker = worker ?: return
        for (start in HomeWidgets.starts(context)) {
            if (!sent.add(start.key)) continue
            call(
                worker,
                "start",
                mapOf(
                    "server_id" to start.serverId,
                    "service_id" to start.serviceId,
                    "key" to start.key,
                ),
            )
        }
        if (isUpdateWanted) {
            isUpdateWanted = false
            call(worker, "update", null)
        }
    }

    private fun call(worker: Worker, method: String, arguments: Any?) {
        open++
        giveUpAfter(LIMIT)
        val done = {
            // A lost worker does not count any more.
            if (this.worker === worker) {
                open--
                if (open == 0) finish()
            }
        }
        worker.channel.invokeMethod(
            method,
            arguments,
            object : MethodChannel.Result {
                override fun success(result: Any?) = done()

                override fun error(code: String, message: String?, details: Any?) = done()

                override fun notImplemented() = done()
            },
        )
    }

    private fun finish() {
        handler.removeCallbacks(giveUp)
        isRunning = false
        isUpdateWanted = false
        worker = null
        sent.clear()
        open = 0
        val engine = headless
        headless = null
        // Not inside a call of the engine itself.
        if (engine != null) handler.post { engine.destroy() }
        val waiting = onFinished.toList()
        onFinished.clear()
        waiting.forEach { it() }
    }

    fun openInApp() {
        app?.channel?.invokeMethod("open", null)
    }
}
