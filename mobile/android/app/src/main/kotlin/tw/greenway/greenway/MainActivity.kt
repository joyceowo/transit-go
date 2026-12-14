package tw.greenway.greenway

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.*
import android.content.*
import android.os.Build
import android.content.pm.PackageManager
import android.Manifest

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if(intent.action=="tw.greenway.RESUME_RIDE"){
            flutterEngine?.let { MethodChannel(it.dartExecutor.binaryMessenger,"greenway/ride").invokeMethod("resumeRide",null) }
        }
    }
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        RideReceiver.restore(this)
        CommuteReceiver.schedule(this)
        MethodChannel(engine.dartExecutor.binaryMessenger, "greenway/ride").setMethodCallHandler { call, result ->
            when (call.method) {
                "workWidget", "pinWidget" -> result.success(WorkWidget.sync(this,call.arguments as? Int, call.method=="pinWidget"))
                "commutes" -> result.success(CommuteReceiver.schedule(this, call.argument("pins")))
                "journeyNotice" -> result.success(RideReceiver.notice(this,
                    call.argument<String>("title") ?: "", call.argument<String>("body") ?: "", 721))
                "share" -> {
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                        .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                    startActivity(Intent.createChooser(send, "分享行程"))
                    result.success(true)
                }
                "exact" -> result.success(RideReceiver.exact(this))
                "exactSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= 31) startActivity(Intent(
                            android.provider.Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                            android.net.Uri.parse("package:$packageName")))
                        result.success(true)
                    } catch (_: ActivityNotFoundException) { result.success(false) }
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
                "cancel" -> { RideReceiver.cancel(this); result.success(true) }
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
                    val prefs=getSharedPreferences("ride", MODE_PRIVATE)
                    if (prefs.getString("token", null)==call.argument<String>("token"))
                        prefs.edit().putBoolean("sent"+call.argument<Int>("id"),true).apply()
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
        if (intent.action != null) {
            restore(context)
            return
        }
        if (System.currentTimeMillis() <= intent.getLongExtra("until",0))
            post(context, intent.getStringExtra("token"), intent.getIntExtra("id",-1),
                intent.getStringExtra("title") ?: return, intent.getStringExtra("body") ?: return)
    }
    companion object {
        const val CHANNEL = "ride_alerts"
        fun exact(c: Context) = Build.VERSION.SDK_INT < 31 ||
            c.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

        // Only the current confirmed ride has an alarm. Persist no GPS coordinates.
        fun schedule(c: Context, token: String, event: Map<String, Any>?): Boolean {
            val prefs = c.getSharedPreferences("ride", Context.MODE_PRIVATE)
            if (token == prefs.getString("token",null) && prefs.getBoolean("sent0",false)) return enabled(c)
            cancel(c)
            val edit = prefs.edit().putString("token",token).putInt("count",1)
            if (event != null) edit.putLong("time",(event["time"] as Number).toLong())
                .putLong("until",(event["until"] as Number).toLong())
                .putString("title",event["title"] as String).putString("body",event["body"] as String)
            edit.apply()
            restore(c)
            return enabled(c)
        }
        fun restore(c: Context) {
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
            repeat(count) { id ->
                PendingIntent.getBroadcast(c,id,Intent(c,RideReceiver::class.java),
                    PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let {
                    c.getSystemService(AlarmManager::class.java).cancel(it)
                    it.cancel()
                }
            }
            c.getSystemService(NotificationManager::class.java).cancel(718)
        }
        @Suppress("DEPRECATION")
        fun notice(c: Context, title: String, body: String, id: Int = 719): Boolean {
            if (!enabled(c)) return false
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, CHANNEL) else Notification.Builder(c)
            val open = PendingIntent.getActivity(c, 719, Intent(c, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE)
            val notice = builder.setSmallIcon(R.drawable.ic_relay_notification).setColor(0xff00777f.toInt())
                .setContentTitle(if (id == 719) "示範 · $title" else title).setContentText(body).setStyle(Notification.BigTextStyle().bigText(body))
                .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true).setContentIntent(open).build()
            return try {
                c.getSystemService(NotificationManager::class.java).notify(id, notice)
                true
            } catch (_: SecurityException) { false }
        }
        @Suppress("DEPRECATION")
        fun post(c: Context, token: String?, id: Int, title: String, body: String) {
            val prefs=c.getSharedPreferences("ride", Context.MODE_PRIVATE)
            if (token == null || token != prefs.getString("token",null) || prefs.getBoolean("sent$id",false) || !enabled(c)) return
            prefs.edit().putBoolean("sent$id",true).apply()
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c,CHANNEL) else Notification.Builder(c)
            val open=PendingIntent.getActivity(c,718,Intent(c,MainActivity::class.java).setAction("tw.greenway.RESUME_RIDE").addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE)
            val notification=builder.setSmallIcon(R.drawable.ic_relay_notification).setColor(0xff00777f.toInt()).setContentTitle(title)
                .setContentText(body).setStyle(Notification.BigTextStyle().bigText(body)).setContentIntent(open)
                .setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE).setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL).build()
            try { c.getSystemService(NotificationManager::class.java).notify(718,notification) } catch (_: SecurityException) {}
        }
    }
}
