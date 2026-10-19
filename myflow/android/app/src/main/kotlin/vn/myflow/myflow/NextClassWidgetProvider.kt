package vn.myflow.myflow

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class NextClassWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.next_class_widget)
            views.setTextViewText(R.id.w_label, widgetData.getString("w_label", "MyFlow"))
            views.setTextViewText(
                R.id.w_title, widgetData.getString("w_title", "Mở MyFlow để xem lịch"))
            views.setTextViewText(R.id.w_time, widgetData.getString("w_time", ""))
            val place = widgetData.getString("w_place", "") ?: ""
            views.setTextViewText(R.id.w_place, place)
            views.setViewVisibility(R.id.w_place, if (place.isEmpty()) View.GONE else View.VISIBLE)
            views.setOnClickPendingIntent(R.id.w_root, open)
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
