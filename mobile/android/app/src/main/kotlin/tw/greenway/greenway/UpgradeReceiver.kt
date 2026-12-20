package tw.greenway.greenway

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import kotlin.concurrent.thread

class UpgradeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val pending = goAsync()
        ReminderRestore.request(context.applicationContext) { pending.finish() }
    }
}

// Both callers run on the main looper. Coalesce only passive restores, never
// an alarm delivery, a settings edit, a clock change or a boot broadcast.
internal object ReminderRestore {
    private val main = Handler(Looper.getMainLooper())
    private val completions = mutableListOf<() -> Unit>()
    private var reading = false
    private var completedAt: Long? = null

    fun request(app: Context, finish: (() -> Unit)? = null) {
        val start = SystemClock.elapsedRealtime()
        if (finish != null) Log.i("TransitStartup", "upgrade received")
        if (completedAt?.let { start - it < 10000L } == true) {
            finish?.invoke()
            return
        }
        if (finish != null) completions.add(finish)
        if (reading) return
        reading = true
        thread(name = "reminder-read") {
            // Trigger all XML reads before waiting for any one. Do not copy
            // settings or schedule from a snapshot that could become stale.
            try {
                val stores = listOf("ride", "lastService", "commutes").map {
                    app.getSharedPreferences(it, Context.MODE_PRIVATE)
                }
                stores.forEach { it.contains("rows") }
            } finally {
                main.post {
                    val ready = SystemClock.elapsedRealtime()
                    try {
                        var success = true
                        fun restoreOne(name: String, block: () -> Unit) {
                            try {
                                block()
                            } catch (e: Exception) {
                                success = false
                                Log.w("TransitStartup", "restore $name failed: ${e.javaClass.simpleName}")
                            }
                        }
                        restoreOne("ride") { RideReceiver.restore(app) }
                        restoreOne("last") { LastServiceReceiver.restore(app) }
                        restoreOne("commute") { CommuteReceiver.schedule(app) }
                        if (success) completedAt = SystemClock.elapsedRealtime()
                        Log.i("TransitStartup", "restore readMs=${ready-start} mainMs=${SystemClock.elapsedRealtime()-ready}")
                    } finally {
                        reading = false
                        completions.forEach { it() }
                        completions.clear()
                    }
                }
            }
        }
    }
}
