package tw.greenway.greenway

import android.app.Application
import android.os.Build
import android.os.Process
import android.os.SystemClock
import android.util.Log

open class TransitApplication : Application() {
    open fun lastClockOffset(): Long = 0L

    private val constructed = SystemClock.elapsedRealtime()

    override fun onCreate() {
        super.onCreate()
        val start = Process.getStartElapsedRealtime()
        val requestMs = if (Build.VERSION.SDK_INT >= 34) start - Process.getStartRequestedElapsedRealtime() else -1
        Log.i("TransitStartup", "application processMs=${SystemClock.elapsedRealtime() - start} requestToProcessMs=$requestMs applicationInitMs=${SystemClock.elapsedRealtime() - constructed}")
    }
}
