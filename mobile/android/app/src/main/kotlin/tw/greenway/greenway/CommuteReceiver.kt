package tw.greenway.greenway

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import org.json.JSONArray
import java.util.Calendar
import java.util.TimeZone

// The next occurrence is scheduled independently of the current ride alarm.
class CommuteReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val now = System.currentTimeMillis()
        if (intent.action == null) {
            val due = intent.getLongExtra("due", 0L)
            if (now in due..(due + 300000L)) {
                val names = intent.getStringExtra("names") ?: return
                RideReceiver.notice(context, "出門提醒", "$names · 預計 5 分鐘內出門，請確認最新班次。", 720)
            }
        }
        schedule(context)
    }

    companion object {
        fun schedule(c: Context, pins: List<Map<String, Any>>? = null): Boolean {
            val prefs = c.getSharedPreferences("commutes", Context.MODE_PRIVATE)
            if (pins != null) prefs.edit().putString("pins", JSONArray(pins).toString()).apply()
            val rows = JSONArray(prefs.getString("pins", "[]") ?: "[]")
            if (pins == null && rows.length() == 0) return true
            val now = System.currentTimeMillis()
            var earliest = Long.MAX_VALUE
            val names = mutableListOf<String>()
            for (i in 0 until rows.length()) {
                val row = rows.getJSONObject(i)
                val days = row.getJSONArray("days")
                val minute = row.getInt("minute")
                for (offset in 0..8) {
                    val clock = Calendar.getInstance(TimeZone.getTimeZone("Asia/Taipei")).apply {
                        timeInMillis = now
                        add(Calendar.DATE, offset)
                        set(Calendar.HOUR_OF_DAY, minute / 60)
                        set(Calendar.MINUTE, minute % 60)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                    }
                    val day = (clock.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
                    if ((0 until days.length()).none { days.getInt(it) == day }) continue
                    val due = clock.timeInMillis - 300000L
                    if (due <= now) continue
                    if (due < earliest) {
                        earliest = due
                        names.clear()
                    }
                    if (due == earliest) names.add(row.getString("name"))
                    break
                }
            }
            val alarms = c.getSystemService(AlarmManager::class.java)
            val operation = PendingIntent.getBroadcast(c, 720, Intent(c, CommuteReceiver::class.java)
                .putExtra("names", names.joinToString("、")).putExtra("due", earliest),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            alarms.cancel(operation)
            if (names.isEmpty()) return true
            if (RideReceiver.exact(c)) {
                try {
                    alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, earliest, operation)
                    return true
                } catch (_: SecurityException) { /* permission changed */ }
            }
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, earliest, operation)
            return true
        }
    }
}
