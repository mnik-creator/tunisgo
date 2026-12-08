// Copyright (c) 2025 mnik-creator
// Licensed under MIT — see LICENSE file
package com.tunisgo.tunis_go

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone

/**
 * Shared base of the home-screen widgets drawn like the split-flap board at
 * Tunis station: the 4×2 board ([NextTrainWidgetProvider]) and the 2×2
 * "next train" ([NextTrainSmallWidgetProvider]). The user picks either one.
 *
 * The Flutter side (`lib/features/widget/home_widget_service.dart`) stores every
 * favourite as {id, number, from, to, dep (minutes), days (bit0 = Mon … bit6 = Sun)},
 * the labels in the app's language, and — while the app holds a fresh live
 * feed — per-train delays with an expiry time. The next departures are picked
 * here, in Tunis time, so the widgets stay right while the app is closed.
 *
 * Live status is shown only before that expiry; afterwards the widgets fall
 * back to the timetable. Each widget refreshes every 30 min, right after the
 * first train shown has left, and when the live data expires.
 */
abstract class BoardWidgetProvider : HomeWidgetProvider() {

    data class Next(
        val id: String,
        val number: String,
        val from: String,
        val to: String,
        val dep: Int,
        val daysAhead: Int,
        val weekday: Int,
        val live: Live?,
    )

    /** Live status of today's run: delay in minutes (0 = on time) or cancelled. */
    data class Live(val delay: Int, val cancelled: Boolean)

    /** Everything a widget needs to draw itself. */
    class Board(
        val upcoming: List<Next>,
        /** Hidden in builds without the live feed and before the app's first write. */
        val liveKnown: Boolean,
        val liveFresh: Boolean,
        val title: String?,
        val empty: String?,
        val tomorrow: String?,
        val dayNames: List<String>?,
        val labels: JSONObject?,
    ) {
        fun label(key: String): String? = labels?.optString(key)?.takeIf(String::isNotEmpty)
    }

    /** How many departures this widget shows. */
    protected abstract val rows: Int

    protected abstract fun render(context: Context, board: Board): RemoteViews

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val now = Calendar.getInstance(TUNIS)
        val nowMinutes = now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE)

        val liveJson = parse(widgetData.getString(KEY_LIVE, null))
        val liveUntil = liveJson?.optLong("until", 0L) ?: 0L
        val liveFresh = liveUntil > System.currentTimeMillis()
        val liveTrains = if (liveFresh) liveJson?.optJSONObject("trains") else null

        val board = Board(
            upcoming = nextDepartures(
                widgetData.getString(KEY_TRAINS, null), mondayBased(now), nowMinutes, liveTrains,
            ),
            liveKnown = liveJson?.optBoolean("enabled", false) == true,
            liveFresh = liveFresh,
            title = widgetData.getString(KEY_TITLE, null),
            empty = widgetData.getString(KEY_EMPTY, null),
            tomorrow = widgetData.getString(KEY_TOMORROW, null),
            dayNames = widgetData.getString(KEY_DAY_NAMES, null)?.split(','),
            labels = parse(widgetData.getString(KEY_LABELS, null)),
        )

        for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, render(context, board))

        board.upcoming.firstOrNull()?.let { first ->
            scheduleAt(context, REQ_TRAIN, departureCalendar(now, first))
        }
        if (liveFresh) scheduleAt(context, REQ_LIVE, liveUntil + 1_000L)
    }

    private fun nextDepartures(
        json: String?,
        today: Int,
        nowMinutes: Int,
        liveTrains: JSONObject?,
    ): List<Next> {
        if (json.isNullOrEmpty()) return emptyList()
        val list = mutableListOf<Next>()
        val arr = try { JSONArray(json) } catch (e: Exception) { return emptyList() }
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val dep = o.optInt("dep", -1)
            val days = o.optInt("days", 0x7F)
            if (dep < 0 || days == 0) continue
            val id = o.optString("id")
            val live = liveTrains?.optJSONObject(id)?.let {
                Live(delay = it.optInt("d", 0), cancelled = it.optInt("x", 0) == 1)
            }
            for (ahead in 0..7) {
                val weekday = (today + ahead) % 7
                if (days and (1 shl weekday) == 0) continue
                // A late train is still to come until its delayed departure.
                val leaves = if (ahead == 0) dep + (live?.delay ?: 0) else dep
                if (ahead == 0 && leaves <= nowMinutes) continue
                list += Next(
                    id = id,
                    number = o.optString("number"),
                    from = o.optString("from"),
                    to = o.optString("to"),
                    dep = dep,
                    daysAhead = ahead,
                    weekday = weekday,
                    live = if (ahead == 0) live else null,
                )
                break
            }
        }
        return list.sortedWith(compareBy({ it.daysAhead }, { it.dep })).take(rows)
    }

    /** One minute after [next] has left, delay included. */
    private fun departureCalendar(now: Calendar, next: Next): Long {
        val leaves = next.dep + (next.live?.delay ?: 0)
        return (now.clone() as Calendar).apply {
            add(Calendar.DAY_OF_YEAR, next.daysAhead)
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            add(Calendar.MINUTE, leaves + 1)
        }.timeInMillis
    }

    /** Redraw this widget class at [atMillis] (inexact, no permission needed). */
    private fun scheduleAt(context: Context, requestCode: Int, atMillis: Long) {
        val ids = AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, javaClass))
        val intent = Intent(context, javaClass).apply {
            action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
        }
        val pending = PendingIntent.getBroadcast(
            context, requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarms.set(AlarmManager.RTC, atMillis, pending)
    }

    private fun parse(json: String?): JSONObject? =
        if (json.isNullOrEmpty()) null else try { JSONObject(json) } catch (e: Exception) { null }

    private fun mondayBased(c: Calendar): Int = (c.get(Calendar.DAY_OF_WEEK) + 5) % 7

    protected fun hhmm(minutes: Int): String {
        val m = minutes % (24 * 60)
        return "%02d:%02d".format(m / 60, m % 60)
    }

    /** "mar", or the app's word for tomorrow when [preferTomorrow] and the run is tomorrow. */
    protected fun dayLabel(board: Board, next: Next, preferTomorrow: Boolean): String =
        (if (preferTomorrow && next.daysAhead == 1) board.tomorrow else null)
            ?: board.dayNames?.getOrNull(next.weekday)
            ?: "+${next.daysAhead}"

    companion object {
        private val TUNIS: TimeZone = TimeZone.getTimeZone("Africa/Tunis")
        private const val KEY_TRAINS = "widget_trains"
        private const val KEY_TITLE = "widget_title"
        private const val KEY_EMPTY = "widget_empty"
        private const val KEY_TOMORROW = "widget_tomorrow"
        private const val KEY_DAY_NAMES = "widget_day_names"
        private const val KEY_LABELS = "widget_labels"
        private const val KEY_LIVE = "widget_live"
        private const val REQ_TRAIN = 0
        private const val REQ_LIVE = 1
    }
}
