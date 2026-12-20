package tw.greenway.greenway

import android.app.NotificationManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

class WidgetProbeApplication : TransitApplication() {
    override fun onCreate() {
        super.onCreate()
        check(packageName.endsWith(".widgetprobe"))
        val widget = StopWidget()
        val stop = JSONObject("""{"uid":"A","pattern":"P","direction":0,"seq":8}""")
        val row = JSONObject("""{"stopUid":"A","pattern":"P","direction":0,"seq":8,"status":"OK","etaSeconds":120}""")
        val rows = JSONArray()
        for ((key, value) in mapOf("direction" to 1, "seq" to 2, "pattern" to "Q", "stopUid" to "B")) {
            rows.put(JSONObject(row.toString()).put(key, value).put("status","SKIPPED"))
        }
        val board = JSONObject("""{"source":"Tdx","calculatedAt":"2026-12-17T15:59:00.123Z","fetched":"2026-12-17T23:58:59+08:00"}""").put("stops",rows)
        check(runCatching { widget.presentation(stop,board) }.isFailure)
        rows.put(row)
        val result = widget.presentation(stop,board)
        check(result.text == "預估 12/18 00:01" && result.stamp == "12/17 23:58 · ")
        check(widget.presentation(stop,board.put("fallback",true)).stamp.contains("快取"))
        board.put("fallback",false)
        for ((code, label) in mapOf("STALE" to "資料延遲", "SERVICE_ENDED" to "末班車已過",
            "SKIPPED" to "交管不停靠", "NO_SERVICE" to "今日未營運", "NOT_DEPARTED" to "尚未發車")) {
            check(widget.presentation(stop,board.apply { row.put("status", code) }).text == label)
        }
        Log.i("WidgetProbe","board PASS")
        val now = System.currentTimeMillis()
        val event = mapOf("time" to now + 12000, "until" to now + 60000,
            "title" to "測試乘車", "body" to "下一站請下車")
        RideReceiver.cancel(this)
        check(RideReceiver.schedule(this,"probe",event))
        val handler = Handler(Looper.getMainLooper())
        handler.postDelayed({
            val prefs = getSharedPreferences("ride", MODE_PRIVATE)
            val sent = prefs.getLong("sentAt",0)
            check(sent >= now + 12000)
            check(getSystemService(NotificationManager::class.java).activeNotifications.any { it.id == 718 })
            RideReceiver.post(this,"probe",0,"重複","重複")
            check(prefs.getLong("sentAt",0) == sent)
            RideReceiver.cancel(this)
            check(!prefs.contains("token"))
            Log.i("WidgetProbe","ride PASS elapsedMs=${sent-now}")
        },20000)
    }
}
