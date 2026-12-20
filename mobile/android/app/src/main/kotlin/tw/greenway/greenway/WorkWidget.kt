package tw.greenway.greenway

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews
import android.view.View

class WorkWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val minutes = context.getSharedPreferences("work_widget", Context.MODE_PRIVATE).getInt("work", -1)
        val text = if (minutes < 0) "設定抵達時間" else "目標抵達  %02d:%02d".format(minutes / 60, minutes % 60)
        val view = RemoteViews(context.packageName, R.layout.work_widget)
        val prefs = context.getSharedPreferences("work_widget", Context.MODE_PRIVATE)
        val age = System.currentTimeMillis() - prefs.getLong("updated", 0)
        val trip = prefs.getString("trip", null)?.takeIf { age in 0L until 6 * 3600000L }
        view.setTextViewText(R.id.work_time, trip ?: text)
        view.setTextViewText(R.id.work_caption, if (trip == null) "搭搭虎 · 常用行程" else prefs.getString("caption", "搭搭虎 · 行程摘要"))
        view.setTextViewText(R.id.work_steps, if (trip == null) "" else prefs.getString("steps", ""))
        view.setViewVisibility(R.id.work_steps, if (trip == null) View.GONE else View.VISIBLE)
        val intent = Intent(context, MainActivity::class.java).apply {
            action = if (trip == null) Intent.ACTION_MAIN else "tw.greenway.RESUME_RIDE"
            addCategory(Intent.CATEGORY_LAUNCHER)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        view.setOnClickPendingIntent(R.id.widget_body, PendingIntent.getActivity(context, 7, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        manager.updateAppWidget(ids, view)
    }

    companion object {
        // The app supplies service names and scheduled times only. No location lookup or network job.
        fun updateTrip(context: Context, data: Map<*, *>?): Boolean {
            val prefs = context.getSharedPreferences("work_widget", Context.MODE_PRIVATE)
            val edit = prefs.edit()
            if (data?.get("trip") == null) {
                edit.remove("trip").remove("caption").remove("steps").remove("updated")
            } else {
                edit.putString("trip", data["trip"] as String)
                    .putString("caption", data["caption"] as String)
                    .putString("steps", data["steps"] as String)
                    .putLong("updated", System.currentTimeMillis())
            }
            edit.apply()
            val manager = AppWidgetManager.getInstance(context)
            WorkWidget().onUpdate(context, manager, manager.getAppWidgetIds(ComponentName(context, WorkWidget::class.java)))
            return true
        }
        fun sync(context: Context, minutes: Int?, pin: Boolean): Boolean {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, WorkWidget::class.java)
            context.getSharedPreferences("work_widget", Context.MODE_PRIVATE).edit().putInt("work", minutes ?: -1).apply()
            WorkWidget().onUpdate(context, manager, manager.getAppWidgetIds(component))
            return !pin || (Build.VERSION.SDK_INT >= 26 && manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(component, null, null))
        }
    }
}
