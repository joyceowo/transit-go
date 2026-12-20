package tw.greenway.greenway

import android.app.*
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

// Only a user-confirmed ride can start this service. No location history is stored.
class TransferMonitor : Service() {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val ride by lazy { getSharedPreferences("ride", MODE_PRIVATE) }
    private var generation = 0
    private var lastStatus = ""

    override fun onBind(intent: Intent?) = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!BuildConfig.TRANSIT_LIVE) {
            android.util.Log.i("TransitTransfer", "monitor skipped offline")
            stopSelf()
            return START_NOT_STICKY
        }
        val version = ++generation
        main.removeCallbacksAndMessages(null)
        val payload = runCatching { JSONObject(intent?.getStringExtra("payload") ?: "") }.getOrNull()
        if (payload == null || !valid(payload)) {
            stopSelf()
            return START_NOT_STICKY
        }
        lastStatus = ""
        show("轉乘前 10 分鐘開始查詢，確認下車後停止。")
        poll(payload, version)
        return START_NOT_STICKY
    }

    private fun valid(p: JSONObject) =
        ride.getString("token", null) == p.optString("token") &&
            p.optLong("until") > System.currentTimeMillis() && RideReceiver.enabled(this)

    @Suppress("DEPRECATION")
    private fun show(text: String) {
        if (lastStatus == text) return
        lastStatus = text
        val channel = "transfer_monitor"
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(channel, "行程追蹤", NotificationManager.IMPORTANCE_LOW))
            Notification.Builder(this, channel)
        } else Notification.Builder(this)
        val open = PendingIntent.getActivity(this, 723, Intent(this, MainActivity::class.java)
            .setAction("tw.greenway.RESUME_RIDE").addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE)
        startForeground(723, builder.setContentTitle("搭搭虎 · 轉乘追蹤").setContentText(text)
            .setContentIntent(open).setOnlyAlertOnce(true).setOngoing(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setSmallIcon(R.drawable.ic_relay_notification).build())
    }

    private fun poll(p: JSONObject, version: Int) {
        if (!BuildConfig.TRANSIT_LIVE) { stopSelf(); return }
        if (generation != version) return
        if (!valid(p)) { stopSelf(); return }
        val now = System.currentTimeMillis()
        val remaining = ((p.getLong("alight") - now + 999) / 1000).coerceAtLeast(0)
        fun again(delay: Long) {
            main.postDelayed({ poll(p, version) }, minOf(delay, p.getLong("until") - System.currentTimeMillis()))
        }
        if (remaining > 600) { again((remaining - 600) * 1000); return }
        worker.execute {
            var cooldown = 0L
            val response = runCatching {
                val body = p.getJSONObject("body")
                body.put("secondsToAlight", if (body.optJSONObject("incoming") != null) maxOf(1L, remaining) else remaining)
                val connection = URL(p.getString("url")).openConnection() as HttpURLConnection
                try {
                    connection.instanceFollowRedirects = false
                    connection.connectTimeout = 5000
                    connection.readTimeout = 22000
                    connection.requestMethod = "POST"
                    connection.setRequestProperty("Content-Type", "application/json")
                    connection.doOutput = true
                    connection.outputStream.use { it.write(body.toString().toByteArray()) }
                    if (connection.responseCode == 429) {
                        cooldown = connection.getHeaderFieldInt("Retry-After", 60).coerceIn(1, 3600) * 1000L
                    }
                    check(connection.responseCode == 200)
                    val result = connection.inputStream.bufferedReader().use { JSONObject(it.readText()) }
                    check(result.getString("source") == "Tdx" && result.optJSONObject("assessment") != null)
                    result
                } finally { connection.disconnect() }
            }.getOrNull()
            main.post {
                if (generation != version) return@post
                if (!valid(p)) { stopSelf(); return@post }
                if (cooldown > 0) show("查詢額度冷卻中，稍後重試，請留意現場資訊。")
                else if (response == null) show("連線未成功，稍後重試，請留意現場資訊。")
                else evaluate(response, p.getJSONObject("body").getJSONObject("connection"))
                again(maxOf(45000L, cooldown))
            }
        }
    }

    private fun evaluate(result: JSONObject, next: JSONObject) {
        val assessment = result.optJSONObject("assessment") ?: return
        val basis = assessment.optString("basis")
        val delay = result.optInt("incomingDelayMinutes", 0)
        val label = next.optString("name")
        val missed = assessment.optString("status") == "MISSED"
        val ended = basis == "TDX_SERVICE_ENDED"
        val precaution = result.optString("precaution").takeUnless { it.isBlank() || it == "null" }
        val suspended = basis == "TDX_SUSPENDED"
        val connectingDelay = if (basis == "TDX_TRA") result.optInt("connectingDelayMinutes", 0) else 0
        val detail = when {
            ended -> "接續路線末班車已過，請改搭其他路線"
            suspended -> result.optString("suspensionDetail").takeIf { it.isNotBlank() && it != "null" }
                ?.take(120) ?: "TDX 顯示接續班次停駛或取消停靠"
            precaution != null -> precaution
            delay > 0 -> "TDX 顯示搭乘中的臺鐵列車晚 $delay 分鐘"
            connectingDelay > 0 -> "TDX 顯示接續臺鐵列車晚 $connectingDelay 分鐘"
            basis == "SCHEDULE" -> "依表定班次與乘車進度估算"
            else -> "依 TDX 到站資料估算"
        }
        show(detail)
        val manager = getSystemService(NotificationManager::class.java)
        val key = when {
            ended -> "ended"
            suspended -> "suspended"
            precaution != null -> "precaution"
            missed -> "missed"
            delay > 0 || connectingDelay > 0 -> "delay"
            else -> {
                manager.cancel(722)
                return
            }
        }
        val alreadySent = ride.getBoolean(key, false)
        // Correct a visible alert without sounding again or recreating a dismissed notification.
        if (alreadySent && manager.activeNotifications.none { it.id == 722 }) return
        val title = when {
            ended -> "$label 末班車已過"
            suspended -> "$label 停駛或不停靠"
            precaution != null -> "$label 營運異動提醒"
            missed -> "可能趕不上 $label"
            else -> "臺鐵誤點提醒"
        }
        val stamp = java.text.SimpleDateFormat("HH:mm", java.util.Locale.TAIWAN).apply {
            timeZone = java.util.TimeZone.getTimeZone("Asia/Taipei")
        }.format(java.util.Date())
        if (RideReceiver.notice(this, title, "$stamp · $detail，點選查看轉乘。", 722, alreadySent)) {
            ride.edit().putBoolean(key, true).apply()
        }
    }

    override fun onTimeout(startId: Int, fgsType: Int) { stopSelf() }

    override fun onDestroy() {
        generation++
        main.removeCallbacksAndMessages(null)
        worker.shutdownNow()
        super.onDestroy()
    }
}
