package tw.greenway.greenway

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin

class OfflineJob : JobService() {
    companion object {
        private const val ID = 725
        private var busy = false

        // Both engines enter on the Android main thread.
        fun acquire(): Boolean {
            if (busy) return false
            busy = true
            return true
        }

        fun release() { busy = false }

        fun configure(c: Context, enabled: Boolean): Boolean {
            val scheduler = c.getSystemService(JobScheduler::class.java)
            if (!enabled || !BuildConfig.TRANSIT_LIVE) {
                scheduler.cancel(ID)
                return true
            }
            val job = JobInfo.Builder(ID, ComponentName(c, OfflineJob::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPersisted(true)
                .setPeriodic(12 * 3600000L)
                .build()
            return scheduler.schedule(job) == JobScheduler.RESULT_SUCCESS
        }
    }

    private var engine: FlutterEngine? = null

    override fun onStartJob(params: JobParameters): Boolean {
        if (!BuildConfig.TRANSIT_LIVE) {
            Log.i("TransitOffline", "job skipped offline")
            return false
        }
        if (!acquire()) return false
        try {
            val worker = FlutterEngine(this, null, false)
            engine = worker
            worker.plugins.add(SharedPreferencesPlugin())
            MethodChannel(worker.dartExecutor.binaryMessenger, "greenway/offline")
                .setMethodCallHandler { call, result ->
                    result.success(null)
                    if (engine === worker && call.method == "done") {
                        Log.i("TransitOffline", "finished: ${call.arguments}")
                        close()
                        jobFinished(params, false)
                    }
                }
            val path = FlutterInjector.instance().flutterLoader().findAppBundlePath()
            worker.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(path, "refreshOffline"))
            return true
        } catch (e: RuntimeException) {
            Log.w("TransitOffline", "Cannot start refresh", e)
            close()
            return false
        }
    }

    private fun close() {
        engine?.destroy()
        engine = null
        release()
    }

    override fun onStopJob(params: JobParameters): Boolean {
        close()
        return true
    }
}
