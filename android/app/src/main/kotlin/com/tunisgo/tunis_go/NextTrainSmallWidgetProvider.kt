// Copyright (c) 2025 mnik-creator
// Licensed under MIT — see LICENSE file
package com.tunisgo.tunis_go

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent

/**
 * 2×2 home-screen widget "Prochain": the next favourite train only, its
 * departure time on four large flaps, the destination flap and a status
 * line (concept 02 in `design/widget-concepts/`).
 *
 * The status pill shows live data only while it is fresh (on time, delay,
 * cancelled); otherwise the line names the departure station, or the day
 * when the next run is not today. The header shows the live mark in place
 * of the second-language line in builds that have the live feed.
 */
class NextTrainSmallWidgetProvider : BoardWidgetProvider() {

    override val rows = 1

    override fun render(context: Context, board: Board): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.next_train_widget_small)
        board.label("next")?.let { views.setTextViewText(R.id.small_title, it) }
        board.empty?.let { views.setTextViewText(R.id.small_empty, it) }

        // Live mark when the build has the feed, the board's other language otherwise.
        board.label("altNext")?.let { views.setTextViewText(R.id.small_alt, it) }
        board.label("live")?.let {
            views.setTextViewText(R.id.small_live, if (board.liveFresh) "● $it" else "○ $it")
        }
        views.setTextColor(
            R.id.small_live,
            context.getColor(if (board.liveFresh) R.color.widget_live_on else R.color.widget_live_off),
        )
        views.setViewVisibility(R.id.small_live, if (board.liveKnown) View.VISIBLE else View.GONE)
        views.setViewVisibility(R.id.small_alt, if (board.liveKnown) View.GONE else View.VISIBLE)

        val next = board.upcoming.firstOrNull()
        views.setViewVisibility(R.id.small_empty, if (next == null) View.VISIBLE else View.GONE)
        views.setViewVisibility(R.id.small_content, if (next == null) View.GONE else View.VISIBLE)

        if (next != null) {
            val time = hhmm(next.dep)
            listOf(R.id.small_h1, R.id.small_h2, R.id.small_m1, R.id.small_m2)
                .forEachIndexed { d, viewId ->
                    views.setTextViewText(viewId, (if (d < 2) time[d] else time[d + 1]).toString())
                }
            views.setTextViewText(R.id.small_dest, "→ ${next.to}")
            views.setTextViewText(R.id.small_number, "N° ${next.number}")

            val (status, color, pill) = statusOf(board, next)
            views.setTextViewText(R.id.small_status, status)
            views.setTextColor(R.id.small_status, context.getColor(color))
            views.setInt(R.id.small_status, "setBackgroundResource", pill)
            views.setContentDescription(
                R.id.small_content,
                listOf("N° ${next.number}", next.from, next.to, time, status).joinToString(", "),
            )
        }

        // Only the visible card opens the app, not the empty part of the launcher cell.
        views.setOnClickPendingIntent(
            R.id.small_card,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
        )
        // Launchers reapply new views onto the old ones, so the click that older
        // versions set on the root would survive an update: clear it explicitly.
        views.setOnClickPendingIntent(R.id.small_root, null)
        return views
    }

    /** Text, colour and pill background of the status line. */
    private fun statusOf(board: Board, next: Next): Triple<String, Int, Int> {
        if (next.daysAhead > 0) {
            return Triple(
                dayLabel(board, next, preferTomorrow = true),
                R.color.widget_status_muted,
                R.drawable.widget_pill_muted,
            )
        }
        val live = next.live
            ?: return Triple(next.from, R.color.widget_status_muted, 0)
        return when {
            live.cancelled -> Triple(
                "✕ ${board.label("cancelled") ?: ""}".trim(),
                R.color.widget_flap_gold,
                R.drawable.widget_pill_gold,
            )
            live.delay > 0 -> Triple(
                (board.label("delay") ?: "+{m} min").replace("{m}", "${live.delay.coerceAtMost(999)}"),
                R.color.widget_flap_gold,
                R.drawable.widget_pill_gold,
            )
            else -> Triple(
                "● ${board.label("onTime") ?: ""}".trim(),
                R.color.widget_status_ok,
                R.drawable.widget_pill_ok,
            )
        }
    }
}
