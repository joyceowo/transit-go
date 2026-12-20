package tw.greenway.greenway

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.PersistableBundle
import android.util.Log

// One local, network-free deadline for the next inexact reminder. The alarm
// remains necessary because JobScheduler can defer work in idle mode.
class LastServiceJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        val target = params.extras.getLong("target")
        val prefs = getSharedPreferences("lastService", MODE_PRIVATE)
        if (target > 0 && prefs.getLong("target", 0L) == target) {
            LastServiceReceiver.schedule(this, source = "deadline")
        }
        return false
    }

    override fun onStopJob(params: JobParameters) = false

    companion object {
        private const val ID = 727

        fun update(context: Context, target: Long, margin: Long) {
            val scheduler = context.getSystemService(JobScheduler::class.java)
            try {
                if (target == 0L) {
                    scheduler.cancel(ID)
                    return
                }
                val wait = (target - System.currentTimeMillis()).coerceAtLeast(0L)
                // Long waits can end with a cold process. Reserve up to half
                // the opted-in cushion for dispatch, without moving the target.
                val slack = minOf(margin, 60000L)
                val deadlineLead = minOf(slack / 2, 30000L)
                val job = JobInfo.Builder(ID, ComponentName(context, LastServiceJob::class.java))
                    .setMinimumLatency((wait - slack).coerceAtLeast(0L))
                    .setOverrideDeadline((wait - deadlineLead).coerceAtLeast(0L) + 250L)
                    .setExtras(PersistableBundle().apply { putLong("target", target) })
                    .build()
                if (scheduler.schedule(job) != JobScheduler.RESULT_SUCCESS) {
                    Log.w("TransitLast", "Backup job rejected")
                }
            } catch (_: RuntimeException) {
                Log.w("TransitLast", "Backup job unavailable")
            }
        }
    }
}
