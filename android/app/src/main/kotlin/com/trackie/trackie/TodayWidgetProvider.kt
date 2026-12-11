package com.trackie.trackie

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * "Today" home-screen widget: progress and the next three tasks. The data is
 * written by lib/core/platform/home_widget_sync.dart after every change;
 * tapping a task opens it in the app (trackie://occurrence/<id>).
 */
class TodayWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val rows = listOf(
            Triple(R.id.row0, R.id.row0_time, R.id.row0_title),
            Triple(R.id.row1, R.id.row1_time, R.id.row1_title),
            Triple(R.id.row2, R.id.row2_time, R.id.row2_title),
        )
        for (widgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.today_widget)
            widgetData.getString("header", null)?.let {
                views.setTextViewText(R.id.header, it)
            }
            views.setTextViewText(R.id.progress, widgetData.getString("progress", "") ?: "")
            views.setOnClickPendingIntent(
                R.id.widget_root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
            )

            rows.forEachIndexed { i, (row, time, title) ->
                val id = widgetData.getString("row${i}_id", "") ?: ""
                if (id.isEmpty()) {
                    views.setViewVisibility(row, View.GONE)
                } else {
                    views.setViewVisibility(row, View.VISIBLE)
                    views.setTextViewText(time, widgetData.getString("row${i}_time", "") ?: "")
                    views.setTextViewText(title, widgetData.getString("row${i}_title", "") ?: "")
                    views.setOnClickPendingIntent(
                        row,
                        HomeWidgetLaunchIntent.getActivity(
                            context,
                            MainActivity::class.java,
                            Uri.parse("trackie://occurrence/$id"),
                        ),
                    )
                }
            }

            val empty = widgetData.getString("empty", "") ?: ""
            views.setTextViewText(R.id.empty, empty)
            views.setViewVisibility(R.id.empty, if (empty.isEmpty()) View.GONE else View.VISIBLE)

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
