package com.lancloud.lancloud

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.widget.RemoteViews

/**
 * 桌面小组件：显示会员容量与当前传输进度。
 *
 * Dart 侧通过 `lancloud/uyou_widget` 通道把数据推进来，这里只做持久化 + 重绘，
 * 组件本身不发网络请求，所以被系统回收再拉起也能立刻显示上一次的数据。
 */
object UyouWidgetStore {
    private const val PREFS = "uyou_widget"
    private const val KEY_STORAGE = "storage_text"
    private const val KEY_RATIO = "used_ratio"
    private const val KEY_TITLE = "transfer_title"
    private const val KEY_SUB = "transfer_sub"
    private const val KEY_HAS = "has_transfer"

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun save(
        context: Context,
        storageText: String,
        usedRatio: Double,
        transferTitle: String?,
        transferSub: String?,
        hasTransfer: Boolean,
    ) {
        prefs(context).edit()
            .putString(KEY_STORAGE, storageText)
            .putInt(KEY_RATIO, (usedRatio.coerceIn(0.0, 1.0) * 100).toInt())
            .putString(KEY_TITLE, transferTitle ?: "")
            .putString(KEY_SUB, transferSub ?: "")
            .putBoolean(KEY_HAS, hasTransfer)
            .apply()
        refresh(context)
    }

    fun refresh(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        val component = ComponentName(context, UyouWidgetProvider::class.java)
        val ids = manager.getAppWidgetIds(component)
        if (ids.isEmpty()) return
        for (id in ids) {
            manager.updateAppWidget(id, UyouWidgetProvider.buildViews(context, id))
        }
    }

    fun storageText(context: Context): String =
        prefs(context).getString(KEY_STORAGE, "") ?: ""

    fun ratio(context: Context): Int = prefs(context).getInt(KEY_RATIO, 0)

    fun hasTransfer(context: Context): Boolean = prefs(context).getBoolean(KEY_HAS, false)

    fun title(context: Context): String = prefs(context).getString(KEY_TITLE, "") ?: ""

    fun sub(context: Context): String = prefs(context).getString(KEY_SUB, "") ?: ""
}

class UyouWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, buildViews(context, id))
        }
    }

    companion object {
        fun buildViews(context: Context, widgetId: Int): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.uyou_widget)

            val storage = UyouWidgetStore.storageText(context)
            val ratio = UyouWidgetStore.ratio(context)
            val hasTransfer = UyouWidgetStore.hasTransfer(context)

            views.setTextViewText(
                R.id.widget_storage,
                if (storage.isEmpty()) "打开 App 同步容量" else storage,
            )
            views.setProgressBar(R.id.widget_progress, 100, ratio, false)

            if (hasTransfer) {
                views.setTextViewText(R.id.widget_title, UyouWidgetStore.title(context))
                views.setTextViewText(R.id.widget_subtitle, UyouWidgetStore.sub(context))
                views.setViewVisibility(R.id.widget_transfer_ring, android.view.View.VISIBLE)
            } else {
                views.setTextViewText(R.id.widget_title, "实时显示已开启")
                views.setTextViewText(
                    R.id.widget_subtitle,
                    if (storage.isEmpty()) "点一下打开蓝奏云优享" else "上传 / 下载进度会显示在这里",
                )
                views.setViewVisibility(R.id.widget_transfer_ring, android.view.View.INVISIBLE)
            }

            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("uyou_widget_open", true)
            }
            val pending = PendingIntent.getActivity(
                context,
                widgetId,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            return views
        }

    }
}
