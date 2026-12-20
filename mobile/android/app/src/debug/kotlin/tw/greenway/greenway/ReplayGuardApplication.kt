package tw.greenway.greenway

import android.Manifest
import android.app.NotificationManager
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.util.Log

// Dedicated emulator package. The merged manifest must deny all network sockets.
class ReplayGuardApplication : TransitApplication() {
    override fun onCreate() {
        super.onCreate()
        check(packageName.endsWith(".replayguard") && !BuildConfig.TRANSIT_LIVE)
        check(checkSelfPermission(Manifest.permission.INTERNET) == PackageManager.PERMISSION_DENIED)
        val handler = Handler(Looper.getMainLooper())
        handler.postDelayed({ exercise() }, 3000)
    }

    private fun exercise() {
        val notifications = RideReceiver.enabled(this)
        val location = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        Log.i("ReplayGuard", "internet=false notifications=$notifications location=$location")
        getSharedPreferences("stop_widget", MODE_PRIVATE).edit()
            .putString("selection", """{"stop":"fixture","url":"https://fixture.invalid/board"}""").apply()
        StopWidget().onUpdate(this, AppWidgetManager.getInstance(this), intArrayOf(99999))
        val scheduler = getSystemService(JobScheduler::class.java)
        check(OfflineJob.configure(this, true) && scheduler.getPendingJob(725) == null)
        val job = JobInfo.Builder(726, ComponentName(this, OfflineJob::class.java))
            .setOverrideDeadline(1000).build()
        check(scheduler.schedule(job) == JobScheduler.RESULT_SUCCESS)
        val now = System.currentTimeMillis()
        RideReceiver.cancel(this)
        RideReceiver.schedule(this, "fixture", mapOf("time" to now + 5000, "until" to now + 120000,
            "title" to "Replay", "body" to "Test ride"))
        val minute = ((now / 60000 + 480 + 5) % 1440).toInt()
        LastServiceReceiver.schedule(this, listOf(mapOf("last" to minute, "lead" to 10, "title" to "Replay")))
        startService(Intent(this, TransferMonitor::class.java).putExtra("payload",
            """{"token":"fixture","until":${now + 60000},"alight":$now,"url":"https://fixture.invalid/transfer"}"""))
        Handler(Looper.getMainLooper()).postDelayed({
            val active = getSystemService(NotificationManager::class.java).activeNotifications.map { it.id }
            check((718 in active) == notifications && (724 in active) == notifications && 723 !in active)
            Log.i("ReplayGuard", "PASS notifications=$notifications ride=${718 in active} last=${724 in active}")
            RideReceiver.cancel(this)
            LastServiceReceiver.schedule(this, emptyList())
            getSystemService(NotificationManager::class.java).cancelAll()
        }, 14000)
    }
}
