package tw.greenway.greenway

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.app.KeyguardManager
import android.os.PowerManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import org.json.JSONArray

class LastServiceReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        schedule(context, source = intent.action ?: "alarm")
    }

    companion object {
        private const val ID = 724
        private const val CHECK = "tw.greenway.LAST_CHECK"
        private const val MINUTE = 60000L
        private const val DAY = 1440 * MINUTE

        private val handler = Handler(Looper.getMainLooper())
        private var callback: Runnable? = null

        fun restore(c: Context) {
            if (c.getSharedPreferences("lastService", Context.MODE_PRIVATE)
                    .getString("rows", "[]") != "[]") schedule(c, source = "restore")
        }

        // Taiwan wall time, including reminders that fall before midnight.
        fun schedule(c: Context, changes: List<Map<String, Any>>? = null, source: String = "edit", cushion: Boolean? = null, minutes: Int? = null): Boolean {
            val prefs = c.getSharedPreferences("lastService", Context.MODE_PRIVATE)
            val allowEarly = cushion ?: prefs.getBoolean("cushion", true)
            val leadMinutes = (minutes ?: prefs.getInt("minutes", 1)).takeIf { it in listOf(1, 3, 5, 10) } ?: 1
            val app = c.applicationContext
            val offset = (app as? TransitApplication)?.lastClockOffset() ?: 0L
            val now = System.currentTimeMillis() + offset
            val exact = RideReceiver.exact(c)
            // Only a scheduled delivery may use the reserved window. Editing, opening
            // the app or restoring after reboot must never fire an early alert.
            val scheduled = source == "alarm" || source == "deadline" ||
                source == "standby" || source == CHECK
            // When idle, the OS may throttle a second wakeup. Include nearby
            // departures in the same notice, but never exceed the user's lead.
            val earlyFor = prefs.getLong("earlyFor", 0L)
            val windowOpen = scheduled && allowEarly && !exact && earlyFor > 0L &&
                now >= earlyFor - prefs.getLong("margin", 0L)
            val includeThrough = if (windowOpen) now + leadMinutes * MINUTE else now
            val rows = changes?.let { JSONArray(it) } ?: JSONArray(prefs.getString("rows", "[]"))
            val manager = c.getSystemService(AlarmManager::class.java)
            val alarm = PendingIntent.getBroadcast(c, ID, Intent(c, LastServiceReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val check = PendingIntent.getBroadcast(c, ID,
                Intent(c, LastServiceReceiver::class.java).setAction(CHECK), PendingIntent.FLAG_IMMUTABLE)
            callback?.let { handler.removeCallbacks(it) }
            callback = null
            var earliest = Long.MAX_VALUE
            val midnight = (now + 8 * 3600000L) / DAY * DAY - 8 * 3600000L
            val sent = prefs.getStringSet("sent", emptySet()).orEmpty()
            val keep = mutableSetOf<String>()
            val due = linkedMapOf<String, String>()
            var next = Long.MAX_VALUE
            for (i in 0 until rows.length()) {
                val row = rows.getJSONObject(i)
                val minute = row.optInt("last", -1)
                val lead = row.optInt("lead", 0)
                if (minute !in 0..1439 || lead !in listOf(10, 20, 30, 60)) continue
                var departure = midnight + minute * MINUTE
                if (departure <= now) departure += DAY
                val title = row.getString("title")
                val key = "$departure:$title"
                var trigger = departure - lead * MINUTE
                if (key in sent || trigger <= includeThrough) {
                    if (key in sent) keep.add(key)
                    else {
                        earliest = minOf(earliest, trigger)
                        val day = if (departure >= midnight + DAY) "次日 " else ""
                        due[key] = "%s · 末班 %s%02d:%02d".format(title, day, minute / 60, minute % 60)
                    }
                    trigger += DAY
                }
                next = minOf(next, trigger)
            }
            if (due.isNotEmpty() && RideReceiver.notice(c, "末班車提醒",
                    due.values.joinToString("\n") + "\n臺灣時間 · 自訂班表，請確認營運公告", ID)) {
                keep.addAll(due.keys)
                val delay = System.currentTimeMillis() + offset - earliest
                val locked = c.getSystemService(KeyguardManager::class.java).isKeyguardLocked
                val idle = c.getSystemService(PowerManager::class.java).isDeviceIdleMode
                Log.i("TransitLast", "posted via=$source deltaMs=$delay locked=$locked idle=$idle saver=${c.getSystemService(PowerManager::class.java).isPowerSaveMode} count=${due.size}")
            }
            val target = if (next == Long.MAX_VALUE) 0L else next - offset
            // Reopening the app or a late checkpoint must not keep halving the
            // cushion and postponing the original alarm.
            val samePlan = prefs.getLong("target", 0L) == target &&
                prefs.getInt("minutes", 1) == leadMinutes &&
                prefs.getLong("earlyFor", 0L) == next
            val margin = when {
                !allowEarly || exact || target == 0L -> 0L
                samePlan -> prefs.getLong("margin", 0L).coerceIn(0L, leadMinutes * MINUTE)
                else -> minOf(leadMinutes * MINUTE, (next - now) / 2)
            }
            prefs.edit().putString("rows", rows.toString()).putStringSet("sent", keep)
                .putLong("target", target).putLong("margin", margin).putInt("minutes", leadMinutes)
                .putBoolean("cushion", allowEarly).putLong("earlyFor", if (margin > 0) next else 0L).apply()
            if (source == Intent.ACTION_BOOT_COMPLETED && next != Long.MAX_VALUE) {
                Log.i("TransitLast", "boot restored exact=$exact targetMs=${next - offset} marginMs=$margin")
            }
            manager.cancel(check)
            manager.cancel(alarm)
            if (target == 0L || exact) LastServiceJob.update(app, 0L, 0L)
            if (next == Long.MAX_VALUE) return true
            next -= offset
            // AlarmManager survives process death. The callback avoids batching
            // when the CPU is awake, and is cancelled on every change or alarm.
            if (exact) {
                try {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, alarm)
                    return true
                } catch (_: SecurityException) { /* Permission changed while scheduling. */ }
            }
            // The system can batch inexact alarms. Bound all early paths by
            // the same user-selected window.
            val start = next - margin
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, start, alarm)
            LastServiceJob.update(app, next, margin)
            // A single non-waking check can shorten the batching window on a
            // long-horizon alarm. It never wakes a sleeping device. If delayed
            // into the allowed window it can submit the reminder directly.
            if (start - System.currentTimeMillis() > 10 * MINUTE) {
                manager.set(AlarmManager.RTC, start - 90000L, check)
            }
            // A cached process may run only briefly during battery saver.
            // Use that opportunity inside the user's window; in normal use
            // keep the callback at the requested time. Never hold a wake lock.
            callback = Runnable {
                val remaining = next - System.currentTimeMillis()
                val power = app.getSystemService(PowerManager::class.java)
                when {
                    remaining <= 0L -> schedule(app, source = "callback")
                    remaining <= margin && !power.isInteractive &&
                        (power.isPowerSaveMode || power.isDeviceIdleMode) ->
                        schedule(app, source = "standby")
                    else -> {
                        callback = Runnable { schedule(app, source = "callback") }
                            .also { handler.postDelayed(it, remaining) }
                    }
                }
            }.also {
                handler.postDelayed(it, (start - System.currentTimeMillis()).coerceAtLeast(0))
            }
            return true
        }
    }
}
