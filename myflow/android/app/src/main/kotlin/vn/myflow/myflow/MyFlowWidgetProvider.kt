package vn.myflow.myflow

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.graphics.Paint
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.io.File

/**
 * Widget khung cảnh (N4): khung cảnh tuần do app vẽ sẵn thành ảnh, sự kiện kế tiếp kèm phòng mới nếu vừa đổi,
 * hạn gần nhất, và hai nút Chụp, Nói để thêm ngay từ màn hình chính. Widget chỉ đọc dữ liệu app ghi.
 */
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
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("myflow://today")),
                )
                setOnClickPendingIntent(
                    R.id.widget_capture,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("myflow://capture")),
                )
                setOnClickPendingIntent(
                    R.id.widget_voice,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("myflow://voice")),
                )
                setTextViewText(R.id.widget_label, widgetData.getString("mf_label", null) ?: "MyFlow")
                setTextViewText(R.id.widget_title, widgetData.getString("mf_title", null) ?: "Mở MyFlow để xếp lịch")
                setTextViewText(R.id.widget_time, widgetData.getString("mf_time", null) ?: "")
                show(this, R.id.widget_room, widgetData.getString("mf_room", null))
                show(this, R.id.widget_old_room, widgetData.getString("mf_old_room", null))
                setInt(R.id.widget_old_room, "setPaintFlags", Paint.STRIKE_THRU_TEXT_FLAG or Paint.ANTI_ALIAS_FLAG)
                show(this, R.id.widget_deadline, widgetData.getString("mf_deadline", null)?.let { if (it.isEmpty()) it else "Hạn gần nhất · $it" })
                show(this, R.id.widget_alert, widgetData.getString("mf_alert", null)?.let { if (it.isEmpty()) it else "⚠ $it" })
                val scene = widgetData.getString("mf_scene", null)
                val bitmap = scene?.let { path -> File(path).takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.path) } }
                if (bitmap != null) {
                    setImageViewBitmap(R.id.widget_scene, bitmap)
                    setViewVisibility(R.id.widget_scene, View.VISIBLE)
                } else {
                    setViewVisibility(R.id.widget_scene, View.GONE)
                }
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
