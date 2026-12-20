package tw.greenway.greenway

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews

class WorkWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val minutes = context.getSharedPreferences("work_widget", Context.MODE_PRIVATE).getInt("work", -1)
        val text = if (minutes < 0) "設定抵達時間" else "目標抵達  %02d:%02d".format(minutes / 60, minutes % 60)
        val view = RemoteViews(context.packageName, R.layout.work_widget)
        view.setTextViewText(R.id.work_time, text)
        val intent = Intent(context, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            addCategory(Intent.CATEGORY_LAUNCHER)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        view.setOnClickPendingIntent(R.id.widget_body, PendingIntent.getActivity(context, 7, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        manager.updateAppWidget(ids, view)
    }

    companion object {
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
