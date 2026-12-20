package tw.greenway.greenway

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone


class StopWidget : AppWidgetProvider() {
    companion object {
        private const val REFRESH = "tw.greenway.greenway.REFRESH_STOP"
        const val OPEN = "tw.greenway.greenway.OPEN_STOP"
        private val loading = java.util.concurrent.ConcurrentHashMap.newKeySet<String>()
        private val main = android.os.Handler(android.os.Looper.getMainLooper())
        fun selected(c: Context): String? = prefs(c).getString("selection", null)?.let {
            JSONObject(it).optString("stop").takeIf { key -> key.isNotEmpty() }
        }
        private fun prefs(c: Context) = c.getSharedPreferences("stop_widget", Context.MODE_PRIVATE)

        fun pin(c: Context, args: Map<*, *>): Boolean {
            val manager = AppWidgetManager.getInstance(c)
            val component = ComponentName(c, StopWidget::class.java)
            val ids = manager.getAppWidgetIds(component)
            val selection = JSONObject(args).toString()
            if (selection != prefs(c).getString("selection", null)) {
                prefs(c).edit().putString("selection", selection).remove("next").apply()
            }
            if (ids.isNotEmpty()) {
                render(c, ids, JSONObject(selection), "點此更新到站時間", selection = selection)
                c.sendBroadcast(Intent(c, StopWidget::class.java).setAction(REFRESH))
                return true
            }
            return Build.VERSION.SDK_INT >= 26 && manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(component, null, null)
        }

        private fun render(c: Context, ids: IntArray, stop: JSONObject, eta: String, stamp: String = "", selection: String? = null) {
            val view = RemoteViews(c.packageName, R.layout.stop_widget)
            view.setTextViewText(R.id.stop_title, stop.optString("title", "搭搭虎 · 公車到站"))
            view.setTextViewText(R.id.stop_eta, eta)
            view.setTextViewText(R.id.stop_refresh, stamp + "點此更新")
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            view.setOnClickPendingIntent(R.id.stop_refresh, PendingIntent.getBroadcast(c, 11,
                Intent(c, StopWidget::class.java).setAction(REFRESH), flags))
            val open = PendingIntent.getActivity(c, 12, Intent(c, MainActivity::class.java).setAction(OPEN).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), flags)
            view.setOnClickPendingIntent(R.id.stop_title, open)
            view.setOnClickPendingIntent(R.id.stop_eta, open)
            fun publish() {
                // Serialize the final selection check with pin() on the UI thread.
                if (prefs(c).getString("selection", null) == selection) {
                    AppWidgetManager.getInstance(c).updateAppWidget(ids, view)
                }
            }
            if (android.os.Looper.myLooper() == main.looper) publish() else main.post { publish() }
        }
    }

    // DateTimeOffset emits optional fractional seconds and an explicit offset.
    private fun parseTimestamp(value: String): Long {
        val normalized = value.replace(Regex("[.][0-9]+"), "").replace("Z", "+00:00")
        return SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ssXXX", Locale.US).parse(normalized)!!.time
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != REFRESH) return super.onReceive(context, intent)
        val manager = AppWidgetManager.getInstance(context)
        refresh(context, manager.getAppWidgetIds(ComponentName(context, StopWidget::class.java)), "manual")
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        refresh(context, ids, "system")
    }

    private fun refresh(context: Context, ids: IntArray, trigger: String) {
        if (ids.isEmpty()) return
        val pending = goAsync()
        val app = context.applicationContext
        Thread {
            try {
                if (trigger == "system") {
                    android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND)
                }
                // Do not block Activity creation on the widget's preferences.
                val raw = prefs(app).getString("selection", null)
                if (raw == null) {
                    render(app, ids, JSONObject(), "請從即時看板選擇站牌")
                } else if (loading.add(raw)) {
                    try {
                        fetch(app, ids, trigger, raw)
                    } finally {
                        main.post { loading.remove(raw) }
                    }
                }
            } catch (_: Exception) {
                android.util.Log.w("TransitWidget", "trigger=$trigger status=error fetched=0")
            } finally {
                main.post { pending?.finish() }
            }
        }.start()
    }

    private fun fetch(context: Context, ids: IntArray, trigger: String, raw: String) {
        val settings = prefs(context)
        fun record(status: String, fetched: Long = 0) {
            android.util.Log.i("TransitWidget", "trigger=$trigger status=$status fetched=$fetched")
        }
        val stop = JSONObject(raw)
        fun show(text: String, stamp: String = "") {
            render(context, ids, stop, text, stamp, raw)
        }
        if (!BuildConfig.TRANSIT_LIVE) {
            record("offline")
            return show("離線測試")
        }
        val wait = settings.getLong("next", 0) - System.currentTimeMillis()
        if (wait in 1..3600000L) {
            record("cooldown")
            return show("額度冷卻中", "${(wait + 999) / 1000} 秒後 · ")
        }
        try {
            if (trigger == "manual") show("更新中…")
            val conn = URL(stop.getString("url")).openConnection() as HttpURLConnection
            val board = try {
                conn.instanceFollowRedirects = false
                conn.connectTimeout = 2000
                conn.readTimeout = 5500
                if (conn.responseCode == 429) {
                    val seconds = conn.getHeaderFieldInt("Retry-After", 60).coerceIn(1, 3600)
                    val next = System.currentTimeMillis() + seconds * 1000L
                    main.post {
                        if (settings.getString("selection", null) == raw) {
                            settings.edit().putLong("next", next).apply()
                        }
                    }
                    record("429")
                    show("額度已滿，稍後再試")
                    return
                }
                JSONObject(conn.inputStream.bufferedReader().use { it.readText() })
            } finally { conn.disconnect() }
            val result = presentation(stop, board)
            record(result.status, result.fetched)
            show(result.text, result.stamp)
        } catch (_: Exception) {
            record("error")
            show("暫時無法更新")
        }
    }

    internal data class Presentation(val text: String, val stamp: String, val status: String, val fetched: Long)

    internal fun presentation(stop: JSONObject, board: JSONObject): Presentation {
        require(board.getString("source") == "Tdx")
        val rows = board.getJSONArray("stops")
        val row = (0 until rows.length()).asSequence().map { rows.getJSONObject(it) }.first {
            it.getString("stopUid") == stop.getString("uid") &&
                it.getInt("direction") == stop.getInt("direction") &&
                it.getString("pattern") == stop.getString("pattern") &&
                (!stop.has("seq") || it.getInt("seq") == stop.getInt("seq"))
        }
        val time = SimpleDateFormat("MM/dd HH:mm", Locale.TAIWAN).apply {
            timeZone = TimeZone.getTimeZone("Asia/Taipei")
        }
        val calculated = parseTimestamp(board.getString("calculatedAt"))
        val fetched = parseTimestamp(board.getString("fetched"))
        val cached = row.optString("status") == "CACHED" || board.optBoolean("fallback")
        val eta = row.optInt("etaSeconds", -1)
        val text = when (row.optString("status")) {
            "SERVICE_ENDED" -> "末班車已過"
            "NO_SERVICE" -> "今日未營運"
            "SKIPPED" -> "交管不停靠"
            "NOT_DEPARTED" -> "尚未發車"
            "STALE" -> "資料延遲"
            "OK", "CACHED" -> if (eta >= 0) "預估 " + time.format(calculated + eta * 1000L) else "無預估"
            else -> "無預估"
        }
        val status = if (cached) "cached" else if (row.optString("status") == "STALE") "stale" else "ok"
        return Presentation(text, time.format(fetched) + (if (cached) " 快取 · " else " · "), status, fetched)
    }
}
