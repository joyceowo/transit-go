package tw.greenway.greenway

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.*
import android.content.*
import android.os.Build
import android.content.pm.PackageManager
import android.Manifest
import android.widget.RemoteViews

class MainActivity : FlutterActivity() {
    private val createdAt = android.os.SystemClock.elapsedRealtime()
    private fun startup(stage: String) {
        val elapsed = android.os.SystemClock.elapsedRealtime() - createdAt
        val processMs = android.os.SystemClock.elapsedRealtime() - android.os.Process.getStartElapsedRealtime()
        android.util.Log.i("TransitStartup", "$stage elapsedMs=$elapsed processMs=$processMs")
    }
    private var restored = false
    private var ready = false
    private var queuedStop: String? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        io.flutter.FlutterInjector.instance().flutterLoader().startInitialization(applicationContext)
        getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        startup("loaderStarted")
        if (savedInstanceState == null && intent.action == StopWidget.OPEN) {
            queuedStop = StopWidget.selected(this)
        }
        super.onCreate(savedInstanceState)
        startup("activityReady")
    }

    override fun getDartEntrypointArgs(): List<String> {
        // Derive this hint locally. An external intent must never opt out of
        // restoring a user's saved ride, settings or widget selection.
        if (queuedStop != null || intent.action == StopWidget.OPEN) return emptyList()
        // An existing file always takes the full restore path. Do not wait
        // here for XML parsing or copy the entire offline cache on the UI
        // thread. If disk persistence is pending, check in-memory values too.
        val stored = java.io.File(applicationInfo.dataDir, "shared_prefs/FlutterSharedPreferences.xml")
        val fresh = !stored.exists() &&
            getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE).all.isEmpty()
        startup("entryArgs")
        return listOf(if (fresh) "emptyPreferences" else "restorePreferences")
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        if (restored) return
        restored = true
        startup("firstFrame")
        // A new widget tap can arrive between entrypoint selection and Dart
        // installing its handler. Flush only the latest unconsumed selection.
        ready = true
        queuedStop?.let { stop ->
            queuedStop = null
            sendStop(stop)
        }
        // No map or external link can be used before the first screen is drawn.
        flutterEngine?.plugins?.apply {
            add(org.maplibre.maplibregl.MapLibreMapsPlugin())
            add(dev.fluttercommunity.plus.packageinfo.PackageInfoPlugin())
            add(io.flutter.plugins.urllauncher.UrlLauncherPlugin())
        }
        startup("interactivePlugins")
        window.decorView.post {
            if (!isDestroyed) {
                ReminderRestore.request(applicationContext)
            }
        }
    }
    private fun sendStop(stop: String) {
        flutterEngine?.let {
            MethodChannel(it.dartExecutor.binaryMessenger, "greenway/ride").invokeMethod("openStop", stop)
        }
    }

    private var pending: MethodChannel.Result? = null
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == StopWidget.OPEN) {
            val stop = StopWidget.selected(this) ?: return
            if (!ready) queuedStop = stop
            else sendStop(stop)
        }
        if(intent.action=="tw.greenway.RESUME_RIDE"){
            flutterEngine?.let { MethodChannel(it.dartExecutor.binaryMessenger,"greenway/ride").invokeMethod("resumeRide",null) }
        }
    }
    override fun configureFlutterEngine(engine: FlutterEngine) {
        // Replace eager registration. Keep this list in sync with the generated
        // Android registrant (checked by startup_plugins_test.dart).
        startup("engine software=${engine.renderer.isSoftwareRenderingEnabled}")
        engine.plugins.add(io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin())
        engine.plugins.add(com.baseflow.geocoding.GeocodingPlugin())
        startup("launchPlugins")
        MethodChannel(engine.dartExecutor.binaryMessenger, "greenway/ride").setMethodCallHandler { call, result ->
            when (call.method) {
                "appVersion" -> {
                    val info = packageManager.getPackageInfo(packageName, 0)
                    val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                    result.success("${info.versionName}（$code）")
                }
                "fontSettings" -> {
                    result.success(runCatching {
                        startActivity(Intent("android.settings.TEXT_READING_SETTINGS"))
                    }.recoverCatching {
                        startActivity(Intent(android.provider.Settings.ACTION_DISPLAY_SETTINGS))
                    }.isSuccess)
                }
                "appSettings" -> {
                    val intent = Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        android.net.Uri.fromParts("package", packageName, null))
                    result.success(runCatching { startActivity(intent) }.isSuccess)
                }
                "locationPlugin" -> {
                    if (!engine.plugins.has(com.baseflow.geolocator.GeolocatorPlugin::class.java)) {
                        engine.plugins.add(com.baseflow.geolocator.GeolocatorPlugin())
                    }
                    result.success(null)
                }
                "initialStop" -> {
                    startup("dart")
                    ready = true
                    result.success(queuedStop)
                    queuedStop = null
                }
                "relayWidget" -> result.success(WorkWidget.updateTrip(this, call.arguments as? Map<*, *>))
                "workWidget", "pinWidget" -> result.success(WorkWidget.sync(this,call.arguments as? Int, call.method=="pinWidget"))
                "pinStop" -> result.success(BuildConfig.TRANSIT_LIVE && StopWidget.pin(this, call.arguments as Map<*, *>))
                "lastAlerts" -> result.success(LastServiceReceiver.schedule(this,
                    call.argument("rows"), cushion = call.argument("cushion"),
                    minutes = call.argument("minutes")))
                "offlineAcquire" -> result.success(OfflineJob.acquire())
                "offlineRelease" -> {
                    OfflineJob.release()
                    result.success(true)
                }
                "offlineAuto" -> result.success(OfflineJob.configure(this, call.argument<Boolean>("enabled") == true))
                "commutes" -> result.success(CommuteReceiver.schedule(this, call.argument("pins")))
                "journeyNotice" -> result.success(RideReceiver.notice(this,
                    call.argument<String>("title") ?: "", call.argument<String>("body") ?: "",
                    if (call.argument<Boolean>("resumeRide") == true) 722 else 721,
                    segment = call.argument<Int>("segment") ?: 0, segments = call.argument<Int>("segments") ?: 0,
                    labels = call.argument<List<String>>("segmentLabels").orEmpty()))
                "share" -> {
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                        .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                    startActivity(Intent.createChooser(send, "分享行程"))
                    result.success(true)
                }
                "refreshLastAlerts" -> {
                    LastServiceReceiver.restore(this)
                    result.success(RideReceiver.exact(this))
                }
                "exact" -> result.success(RideReceiver.exact(this))
                "lastNotifications" -> result.success(RideReceiver.enabled(this))
                "lastNotificationSettings" -> {
                    val nm = getSystemService(NotificationManager::class.java)
                    val settings = if (Build.VERSION.SDK_INT >= 26) {
                        if (nm.areNotificationsEnabled()) {
                            Intent(android.provider.Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                                .putExtra(android.provider.Settings.EXTRA_CHANNEL_ID, RideReceiver.CHANNEL)
                        } else Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    } else Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        android.net.Uri.parse("package:$packageName"))
                    result.success(runCatching {
                        startActivity(settings.putExtra("android.provider.extra.APP_PACKAGE", packageName))
                        true
                    }.getOrDefault(false))
                }
                "exactSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= 31) startActivity(Intent(
                            android.provider.Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                            android.net.Uri.parse("package:$packageName")))
                        result.success(true)
                    } catch (_: ActivityNotFoundException) { result.success(false) }
                      catch (_: SecurityException) { result.success(false) }
                }
                "enable" -> {
                    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                        if (pending != null) result.success(false) else {
                            pending = result
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 718)
                        }
                    } else result.success(RideReceiver.enabled(this))
                }
                "previewNotice" -> result.success(RideReceiver.notice(this,
                    call.argument<String>("title") ?: "", call.argument<String>("body") ?: ""))
                "watchTransfer" -> {
                    val watch = Intent(this, TransferMonitor::class.java)
                        .putExtra("payload", call.argument<String>("payload"))
                    result.success(runCatching {
                        if (Build.VERSION.SDK_INT >= 26) startForegroundService(watch) else startService(watch)
                    }.getOrNull() != null)
                }
                "cancel" -> {
                    stopService(Intent(this, TransferMonitor::class.java))
                    RideReceiver.cancel(this)
                    result.success(true)
                }
                "schedule" -> {
                    val token = call.argument<String>("token")!!
                    val event = call.argument<List<Map<String, Any>>>("events")!!.firstOrNull()
                    result.success(RideReceiver.schedule(this, token, event))
                }
                "fire" -> {
                    RideReceiver.post(this, call.argument<String>("token"), call.argument<Int>("id")!!,
                        call.argument<String>("title")!!, call.argument<String>("body")!!)
                    result.success(true)
                }
                "skip" -> {
                    RideReceiver.skip(this, call.argument<String>("token"), call.argument<Int>("id")!!)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 718) {
            pending?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED && RideReceiver.enabled(this))
            pending = null
        }
    }
}

class RideReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // A queued broadcast can outlive a cancellation or a revised ETA.
        restore(context)
    }
    companion object {
        const val CHANNEL = "ride_alerts"
        // An awake process can deliver on time even if Android batches inexact
        // alarms. Never hold a wake lock. AlarmManager remains the durable path.
        private val handler = android.os.Handler(android.os.Looper.getMainLooper())
        private var due: Runnable? = null
        private fun clearTimer() {
            due?.let { handler.removeCallbacks(it) }
            due = null
        }
        fun skip(c: Context, token: String?, id: Int) {
            val prefs = c.getSharedPreferences("ride", Context.MODE_PRIVATE)
            if (token == null || prefs.getString("token", null) != token) return
            prefs.edit().putBoolean("sent$id", true).apply()
            if (id == 0) cancelAlarm(c, id)
        }
        fun exact(c: Context) = Build.VERSION.SDK_INT < 31 ||
            c.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

        // Only the current confirmed ride has an alarm. Persist no GPS coordinates.
        fun schedule(c: Context, token: String, event: Map<String, Any>?): Boolean {
            val prefs = c.getSharedPreferences("ride", Context.MODE_PRIVATE)
            if (token == prefs.getString("token",null) && prefs.getBoolean("sent0",false)) return enabled(c)
            val sameRide = token == prefs.getString("token", null)
            if (!sameRide) cancel(c)
            val edit = prefs.edit().putString("token",token).putInt("count",1)
            if (event != null) edit.putLong("time",(event["time"] as Number).toLong())
                .putLong("until",(event["until"] as Number).toLong())
                .putString("title",event["title"] as String).putString("body",event["body"] as String)
            else {
                edit.remove("time").remove("until").remove("title").remove("body")
                cancelAlarm(c, 0)
            }
            edit.apply()
            restore(c)
            return enabled(c)
        }
        fun restore(c: Context) {
            clearTimer()
            val prefs=c.getSharedPreferences("ride",Context.MODE_PRIVATE)
            val token=prefs.getString("token",null) ?: return
            val until=prefs.getLong("until",0)
            val time=prefs.getLong("time",0)
            if (time==0L) return
            val now=System.currentTimeMillis()
            if (until<=now) {cancel(c);return}
            if (prefs.getBoolean("sent0",false)) return
            val title=prefs.getString("title",null) ?: return
            val body=prefs.getString("body",null) ?: return
            if (time<=now) { post(c,token,0,title,body);return }
            val i=Intent(c,RideReceiver::class.java).putExtra("token",token).putExtra("id",0)
                .putExtra("title",title).putExtra("body",body).putExtra("until",until)
            val op=PendingIntent.getBroadcast(c,0,i,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val alarms=c.getSystemService(AlarmManager::class.java)
            try {
                if(exact(c)){
                    alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,time,op)
                    return
                }
            } catch (_: SecurityException) { /* Permission can change between check and scheduling. */ }
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,time,op)
            val app = c.applicationContext
            due = Runnable { restore(app) }.also {
                handler.postDelayed(it, (time - System.currentTimeMillis()).coerceAtLeast(0))
            }
        }
        fun enabled(c: Context): Boolean {
            val nm = c.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= 26) {
                val channel = NotificationChannel(CHANNEL, "轉乘與下車提醒", NotificationManager.IMPORTANCE_HIGH)
                channel.enableVibration(true)
                nm.createNotificationChannel(channel)
                if (nm.getNotificationChannel(CHANNEL).importance == NotificationManager.IMPORTANCE_NONE) return false
            }
            return Build.VERSION.SDK_INT < 24 || nm.areNotificationsEnabled()
        }
        fun cancel(c: Context) {
            val prefs=c.getSharedPreferences("ride",Context.MODE_PRIVATE)
            val count=prefs.getInt("count",0)
            prefs.edit().clear().apply()
            repeat(count) { id -> cancelAlarm(c, id) }
            c.getSystemService(NotificationManager::class.java).cancel(718)
            c.getSystemService(NotificationManager::class.java).cancel(722)
        }
        private fun cancelAlarm(c: Context, id: Int) {
                if (id == 0) clearTimer()
                PendingIntent.getBroadcast(c,id,Intent(c,RideReceiver::class.java),
                    PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let {
                    c.getSystemService(AlarmManager::class.java).cancel(it)
                    it.cancel()
                }
        }
        @Suppress("DEPRECATION")
        private fun addRideAction(builder: Notification.Builder, open: PendingIntent) {
            builder.setSubText("乘車進度")
                .setCategory(Notification.CATEGORY_NAVIGATION)
                .addAction(Notification.Action.Builder(R.drawable.ic_relay_notification, "查看乘車進度", open).build())
        }

        @Suppress("DEPRECATION")
        fun notice(c: Context, title: String, body: String, id: Int = 719, silentUpdate: Boolean = false, segment: Int = 0, segments: Int = 0, labels: List<String> = emptyList()): Boolean {
            if (!enabled(c)) return false
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, CHANNEL) else Notification.Builder(c)
            val open = PendingIntent.getActivity(c, id, Intent(c, MainActivity::class.java)
                .apply { if (id == 722) action = "tw.greenway.RESUME_RIDE" }
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE)
            if (id == 722) {
                addRideAction(builder, open)
                if (segment in 1..segments) {
                    builder.setSubText("乘車進度 · 第 $segment / $segments 段")
                        .setProgress(segments, segment, false)
                }
            }
            val detail = Notification.BigTextStyle().bigText(body)
            if (id == 722 && segment in 1..segments) {
                detail.setBigContentTitle(title).setSummaryText("乘車進度 · $segment / $segments")
            }
            // Keep the standard compact and private lock-screen templates. Only
            // replace the expanded body when the whole trip fits in the row.
            if (Build.VERSION.SDK_INT >= 24 && id == 722 && segments in 2..3 &&
                segment in 1..segments && labels.size == segments &&
                c.resources.configuration.fontScale <= 1.3f) {
                val panel = RemoteViews(c.packageName, R.layout.ride_progress)
                panel.setTextViewText(R.id.ride_title, title)
                panel.setTextViewText(R.id.ride_body, body)
                val dots = intArrayOf(R.id.ride_dot1, R.id.ride_dot2, R.id.ride_dot3)
                val names = intArrayOf(R.id.ride_name1, R.id.ride_name2, R.id.ride_name3)
                if (segments == 2) panel.setViewVisibility(R.id.ride_last, android.view.View.GONE)
                for (i in labels.indices) {
                    panel.setTextViewText(dots[i], if (i+1 < segment) "✓" else (i+1).toString())
                    panel.setInt(dots[i], "setBackgroundResource",
                        if (i+1 == segment) R.drawable.ride_current else R.drawable.work_segment)
                    panel.setTextViewText(names[i], labels[i])
                }
                builder.setStyle(Notification.DecoratedCustomViewStyle()).setCustomBigContentView(panel)
            } else {
                builder.setStyle(detail)
            }
            val notice = builder.setSmallIcon(R.drawable.ic_relay_notification).setColor(0xff00777f.toInt())
                .setContentTitle(if (id == 719) "示範 · $title" else title).setContentText(body)
                .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true).setContentIntent(open)
                .setOnlyAlertOnce(silentUpdate).build()
            return try {
                c.getSystemService(NotificationManager::class.java).notify(id, notice)
                true
            } catch (_: SecurityException) { false }
        }
        @Suppress("DEPRECATION")
        fun post(c: Context, token: String?, id: Int, title: String, body: String) {
            val prefs=c.getSharedPreferences("ride", Context.MODE_PRIVATE)
            if (token == null || token != prefs.getString("token",null) || prefs.getBoolean("sent$id",false) || !enabled(c)) return
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c,CHANNEL) else Notification.Builder(c)
            val open=PendingIntent.getActivity(c,718,Intent(c,MainActivity::class.java).setAction("tw.greenway.RESUME_RIDE").addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE)
            addRideAction(builder, open)
            val notification=builder.setSmallIcon(R.drawable.ic_relay_notification).setColor(0xff00777f.toInt()).setContentTitle(title)
                .setContentText(body).setStyle(Notification.BigTextStyle().bigText(body)).setContentIntent(open)
                .setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE).setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL).build()
            try {
                c.getSystemService(NotificationManager::class.java).notify(718,notification)
                val sentAt = System.currentTimeMillis()
                prefs.edit().putBoolean("sent$id",true).putLong("sentAt",sentAt).apply()
                cancelAlarm(c, id)
            } catch (_: SecurityException) {}
        }
    }
}
