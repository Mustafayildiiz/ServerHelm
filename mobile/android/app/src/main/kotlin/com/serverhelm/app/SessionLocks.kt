package com.serverhelm.app

import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Named locks for the stored session. The app, the job of the widgets and their settings have an
 * engine each, so a lock in Dart would not reach the others. See lib/services/session_lock.dart.
 *
 * Everything runs on the main thread, where the channels call.
 */
object SessionLocks {
    private class Waiting(val owner: FlutterEngine, val result: MethodChannel.Result)

    /** The engine that holds a lock. */
    private val owners = mutableMapOf<String, FlutterEngine>()
    private val queues = mutableMapOf<String, ArrayDeque<Waiting>>()

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "serverhelm/session_lock")
            .setMethodCallHandler { call, result ->
                val name = call.arguments as String
                when (call.method) {
                    "acquire" -> acquire(name, Waiting(engine, result))
                    "release" -> {
                        if (owners[name] === engine) pass(name)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        engine.addEngineLifecycleListener(
            object : FlutterEngine.EngineLifecycleListener {
                override fun onPreEngineRestart() = forget(engine)

                override fun onEngineWillDestroy() = forget(engine)
            },
        )
    }

    /** Whether [engine] is renewing the session. Ending it now would sign the user out. */
    fun isRenewing(engine: FlutterEngine) =
        owners.any { (name, owner) -> owner === engine && name.startsWith("renewal ") }

    private fun acquire(name: String, waiting: Waiting) {
        if (name in owners) {
            queues.getOrPut(name) { ArrayDeque() }.addLast(waiting)
        } else {
            owners[name] = waiting.owner
            waiting.result.success(null)
        }
    }

    private fun pass(name: String) {
        owners.remove(name)
        val queue = queues[name] ?: return
        val next = queue.removeFirstOrNull()
        if (queue.isEmpty()) queues.remove(name)
        if (next != null) acquire(name, next)
    }

    /** An engine that is gone never releases what it holds. */
    private fun forget(engine: FlutterEngine) {
        queues.values.forEach { queue -> queue.removeAll { it.owner === engine } }
        owners.filterValues { it === engine }.keys.forEach(::pass)
    }
}
