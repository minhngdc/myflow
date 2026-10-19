package vn.myflow.myflow

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Paint
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Widget màn hình chính (F5): lớp hoặc ca kế tiếp, phòng mới nếu vừa đổi, hạn gần nhất. Chỉ đọc dữ liệu app ghi. */
class MyFlowWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.myflow_widget).apply {
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
                setTextViewText(R.id.widget_label, widgetData.getString("mf_label", null) ?: "MyFlow")
                setTextViewText(R.id.widget_title, widgetData.getString("mf_title", null) ?: "Mở MyFlow để xếp lịch")
                setTextViewText(R.id.widget_time, widgetData.getString("mf_time", null) ?: "")
                show(this, R.id.widget_room, widgetData.getString("mf_room", null))
                show(this, R.id.widget_old_room, widgetData.getString("mf_old_room", null))
                setInt(R.id.widget_old_room, "setPaintFlags", Paint.STRIKE_THRU_TEXT_FLAG or Paint.ANTI_ALIAS_FLAG)
                show(this, R.id.widget_deadline, widgetData.getString("mf_deadline", null)?.let { if (it.isEmpty()) it else "Hạn gần nhất · $it" })
                show(this, R.id.widget_alert, widgetData.getString("mf_alert", null)?.let { if (it.isEmpty()) it else "⚠ $it" })
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    private fun show(views: RemoteViews, viewId: Int, text: String?) {
        if (text.isNullOrEmpty()) {
            views.setViewVisibility(viewId, View.GONE)
        } else {
            views.setTextViewText(viewId, text)
            views.setViewVisibility(viewId, View.VISIBLE)
        }
    }
}
