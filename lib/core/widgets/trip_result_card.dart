// Copyright (c) 2025 mnik-creator
// Licensed under MIT — see LICENSE file
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/live_config.dart';
import '../../features/live/live_board.dart';
import '../../features/live/live_board_sheet.dart';
import '../../features/live/live_models.dart';
import '../../features/live/live_providers.dart';
import '../helpers/time_helpers.dart';
import '../models/trip.dart';
import '../theme/line_colors.dart';
import '../../l10n/app_localizations.dart';
import 'train_type_badge.dart';

class TripResultCard extends ConsumerWidget {
  const TripResultCard({
    required this.trip,
    required this.onTap,
    this.date,
    this.anyDay = false,
    super.key,
  });

  final Trip trip;
  final VoidCallback onTap;

  /// Day the search is for (today when null).
  final DateTime? date;

  /// "Any day" search: count down to the next day the train runs.
  final bool anyDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = AppLocalizations.of(context);
    final liveIndex = LiveConfig.isEnabled
        ? ref.watch(liveTrainIndexProvider)
        : const <String, List<LiveTrain>>{};
    final live = trip.fromStationName == null || trip.tripCode.isEmpty
        ? null
        : matchTimetableRow(
            liveIndex,
            tripCode: trip.tripCode,
            dbStationName: trip.fromStationName!,
            plannedHhmm: minutesToHHMM(trip.departureTime),
          );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lineColor = LineColors.forCategory(
      isEstimatedTrip(trip.tripCode)
          ? LineCategory.transtu
          : LineColors.fromLineId(trip.lineId),
    );

    final isLate = trip.mayArriveLate;
    final isCancelled = live?.isCancelled ?? false;
    // Cancelled wins over late: the rider must not wait for this train.
    final accent = isCancelled
        ? const Color(0xFFDC2626)
        : isLate
        ? const Color(0xFFD97706)
        : null;
    final cardColor = isCancelled
        ? (isDark ? const Color(0xFF2D0A0A) : const Color(0xFFFEF2F2))
        : isLate
        ? (isDark ? const Color(0xFF2D2007) : const Color(0xFFFFF8EC))
        : (isDark ? const Color(0xFF1F2937) : Colors.white);
    final borderColor = isCancelled
        ? const Color(0xFFDC2626).withValues(alpha: 0.5)
        : isLate
        ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
        : Colors.transparent;
    final timeStyle = TextStyle(
      fontSize: 24,
      fontWeight: FontWeight.bold,
      fontFamily: 'monospace',
      color: accent,
      decoration: isCancelled ? TextDecoration.lineThrough : null,
      decorationColor: accent,
    );

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isLate || isCancelled) ...[
              Row(
                children: [
                  Icon(
                    isCancelled ? Icons.cancel_outlined : Icons.schedule,
                    size: 13,
                    color: accent,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      isCancelled
                          ? loc.live_cancelled_header
                          : live != null && live.eta != null
                          ? loc.live_running_late(live.delayMinutes, live.eta!)
                          : loc.may_arrive_late,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: accent,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ] else if (isEstimatedTrip(trip.tripCode)) ...[
              Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 13,
                    color: Colors.grey.shade500,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      loc.schedule_estimated,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade500,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Text(minutesToHHMM(trip.departureTime), style: timeStyle),
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 12,
                  ),
                  child: Icon(
                    Icons.arrow_forward,
                    size: 16,
                    color:
                        accent?.withValues(alpha: 0.7) ?? Colors.grey.shade400,
                  ),
                ),
                Text(minutesToHHMM(trip.arrivalTime), style: timeStyle),
                const Spacer(),
                TrainTypeBadge(type: trip.trainType),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: lineColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Text(
                        trip.fullTrainNumber,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'monospace',
                        ),
                      ),
                      if (live != null) LiveStatusBadge(call: live, loc: loc),
                      _DepartsIn(
                        trip: trip,
                        date: anyDay ? null : (date ?? DateTime.now()),
                        delayMinutes: (live?.delayMinutes ?? 0) > 0
                            ? live!.delayMinutes
                            : 0,
                        accent: accent,
                      ),
                      Text(
                        '· ${servicesDaysLabel(trip.serviceDays, loc)}',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trip.approximatePrice != null)
                  Container(
                    margin: const EdgeInsetsDirectional.only(start: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '~${trip.approximatePrice!.toStringAsFixed(2)} TND',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF10B981),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// When [trip] leaves its boarding stop: on [date], or on the next day it
/// runs when [date] is null. Null if it doesn't run in the coming week.
DateTime? nextDepartureAt(Trip trip, DateTime? date, DateTime now) {
  DateTime at(DateTime day) => DateTime(
    day.year,
    day.month,
    day.day,
  ).add(Duration(minutes: trip.departureTime));
  if (date != null) return at(date);
  for (var i = 0; i < 8; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    if (trip.serviceDays & (1 << (day.weekday - 1)) == 0) continue;
    final t = at(day);
    if (!t.isBefore(now.subtract(const Duration(minutes: 1)))) return t;
  }
  return null;
}

/// "in 12 min" / "in 1 h 05 min" / "in 2 d", refreshed every 30 s.
class _DepartsIn extends StatefulWidget {
  const _DepartsIn({
    required this.trip,
    required this.date,
    required this.delayMinutes,
    required this.accent,
  });
  final Trip trip;
  final DateTime? date;
  final int delayMinutes;
  final Color? accent;

  @override
  State<_DepartsIn> createState() => _DepartsInState();
}

class _DepartsInState extends State<_DepartsIn> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final now = DateTime.now();
    final planned = nextDepartureAt(widget.trip, widget.date, now);
    if (planned == null) return const SizedBox.shrink();
    final at = planned.add(Duration(minutes: widget.delayMinutes));
    // Round up: 4 min 10 s left reads "in 5 min".
    final secs = at.difference(now).inSeconds;
    final mins = secs <= 0 ? secs ~/ 60 : (secs + 59) ~/ 60;
    final String label;
    var departed = false;
    if (mins < 0) {
      label = loc.departed_already;
      departed = true;
    } else if (mins == 0) {
      label = loc.departs_now;
    } else if (mins < 60) {
      label = loc.departs_in_minutes(mins);
    } else if (mins < 24 * 60) {
      label = loc.departs_in_hours(
        mins ~/ 60,
        (mins % 60).toString().padLeft(2, '0'),
      );
    } else {
      label = loc.departs_in_days((mins / (24 * 60)).round());
    }
    final soon = !departed && mins <= 15;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.schedule,
          size: 13,
          color:
              widget.accent ??
              (soon ? const Color(0xFF10B981) : Colors.grey.shade600),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: soon ? FontWeight.w600 : FontWeight.normal,
            color:
                widget.accent ??
                (departed
                    ? Colors.grey.shade500
                    : soon
                    ? const Color(0xFF10B981)
                    : Colors.grey.shade600),
          ),
        ),
      ],
    );
  }
}
