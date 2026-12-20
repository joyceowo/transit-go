package tw.greenway.greenway

import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName

// Only the isolated transfer probe uses this Application. The system clock,
// API dates and other reminders are deliberately unaffected.
class ProbeApplication : TransitApplication() {
    private var scheduled = false
    override fun lastClockOffset(): Long {
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val offset = prefs.getLong("flutter.lastProbeShift", 0L)
        if (offset != 0L && !scheduled && !prefs.getBoolean("flutter.sleepProbe", false)) {
            scheduled = true
            // Exercise the production service without waiting out a 12-hour period.
            getSystemService(JobScheduler::class.java).schedule(
                JobInfo.Builder(726, ComponentName(this, OfflineJob::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setMinimumLatency(30000)
                    .setOverrideDeadline(55000)
                    .build()
            )
        }
        return offset
    }
}
