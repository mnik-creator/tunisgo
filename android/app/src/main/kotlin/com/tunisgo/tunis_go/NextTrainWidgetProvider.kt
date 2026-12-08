// Copyright (c) 2025 mnik-creator
// Licensed under MIT — see LICENSE file
package com.tunisgo.tunis_go

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent

/**
 * 4×2 home-screen widget "Départs", drawn like the split-flap board at Tunis
 * station: train number, destination, departure time (one flap per digit)
 * and a status flap for the next three favourite departures.
 *
 * LIVE is lit, and delays are shown, only while the app's live data is fresh
 * (see [BoardWidgetProvider]); afterwards the mark dims.
 */
class NextTrainWidgetProvider : BoardWidgetProvider() {

    override val rows = 3

    override fun render(context: Context, board: Board): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.next_train_widget)
        board.title?.let { views.setTextViewText(R.id.widget_title, it) }
        board.empty?.let { views.setTextViewText(R.id.widget_empty, it) }
        board.label("train")?.let { views.setTextViewText(R.id.col_train, it) }
        board.label("dest")?.let { views.setTextViewText(R.id.col_dest, it) }
        board.label("dep")?.let { views.setTextViewText(R.id.col_dep, it) }
        board.label("alt")?.let { views.setTextViewText(R.id.widget_alt, it) }
        board.label("live")?.let {
            views.setTextViewText(R.id.widget_live_on, "● $it")
            views.setTextViewText(R.id.widget_live_off, "○ $it")
        }
        views.setViewVisibility(
            R.id.widget_live_on,
            if (board.liveKnown && board.liveFresh) View.VISIBLE else View.GONE,
        )
        views.setViewVisibility(
            R.id.widget_live_off,
            if (board.liveKnown && !board.liveFresh) View.VISIBLE else View.GONE,
        )

        val hasTrains = board.upcoming.isNotEmpty()
        views.setViewVisibility(R.id.widget_empty, if (hasTrains) View.GONE else View.VISIBLE)
        views.setViewVisibility(R.id.widget_board, if (hasTrains) View.VISIBLE else View.GONE)

        // Unused rows keep blank flaps, like an idle line on the station board.
        for (i in ROWS.indices) {
            val next = board.upcoming.getOrNull(i)
            val time = next?.let { hhmm(it.dep) } ?: "  :  "
            views.setTextViewText(NUMS[i], next?.number ?: "")
            views.setTextViewText(DESTS[i], next?.to ?: "")
            DIGITS[i].forEachIndexed { d, viewId ->
                val ch = if (d < 2) time[d] else time[d + 1]
                views.setTextViewText(viewId, ch.toString().trim())
            }
            val (status, color) = statusOf(context, board, next)
            views.setTextViewText(STATUS[i], status)
            views.setTextColor(STATUS[i], color)
            views.setContentDescription(
                ROWS[i],
                next?.let { listOf("N° ${it.number}", it.to, time, status).joinToString(", ") } ?: "",
            )
        }

        views.setOnClickPendingIntent(
            R.id.widget_root,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
        )
        return views
    }

    /** Status flap: delay or cancellation in gold, on time in emerald, the day for later runs. */
    private fun statusOf(context: Context, board: Board, next: Next?): Pair<String, Int> {
        // Colours come from resources so the light theme gets darker shades on light flaps.
        val text = context.getColor(R.color.widget_flap_text)
        if (next == null) return "" to text
        if (next.daysAhead > 0) {
            return dayLabel(board, next, preferTomorrow = false) to
                context.getColor(R.color.widget_status_muted)
        }
        val live = next.live ?: return "" to text
        val gold = context.getColor(R.color.widget_flap_gold)
        return when {
            live.cancelled -> "✕" to gold
            live.delay > 0 -> "+${live.delay.coerceAtMost(99)}" to gold
            else -> "●" to context.getColor(R.color.widget_status_ok)
        }
    }

    private companion object {
        val ROWS = listOf(R.id.row0, R.id.row1, R.id.row2)
        val NUMS = listOf(R.id.num_0, R.id.num_1, R.id.num_2)
        val DESTS = listOf(R.id.dest_0, R.id.dest_1, R.id.dest_2)
        val STATUS = listOf(R.id.st_0, R.id.st_1, R.id.st_2)
        val DIGITS = listOf(
            listOf(R.id.h1_0, R.id.h2_0, R.id.m1_0, R.id.m2_0),
            listOf(R.id.h1_1, R.id.h2_1, R.id.m1_1, R.id.m2_1),
            listOf(R.id.h1_2, R.id.h2_2, R.id.m1_2, R.id.m2_2),
        )
    }
}
