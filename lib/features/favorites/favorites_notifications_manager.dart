// Copyright (c) 2025 mnik-creator
// Licensed under MIT — see LICENSE file
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/repositories/providers.dart';
import '../notifications/notifications_service.dart';
import '../notifications/scheduled_trips_provider.dart';
import 'favorites_provider.dart';

/// Watches [favoriteTripIdsProvider] and keeps daily departure notifications
/// in sync: schedules on add, cancels on remove. Also watches the one-off
/// reminders list: after any change, every pending notification that neither
/// list accounts for is cancelled, so a removed reminder can't keep firing.
/// Must be read once at app startup to activate the listener.
final favoritesNotificationsManagerProvider = Provider<void>((ref) {
  ref.listen<Set<String>>(favoriteTripIdsProvider, (previous, next) async {
    final prev = previous ?? {};
    final added = next.difference(prev);
    final removed = prev.difference(next);

    for (final tripId in removed) {
      await NotificationsService.instance.cancel(dailyNotificationId(tripId));
    }

    for (final tripId in added) {
      await _scheduleDailyForTrip(ref, tripId);
    }
    await _cancelOrphans(ref);
  });

  ref.listen<Map<String, DateTime?>>(scheduledNotifTripIdsProvider, (
    previous,
    next,
  ) async {
    final removed = (previous?.keys.toSet() ?? {}).difference(
      next.keys.toSet(),
    );
    for (final tripId in removed) {
      await NotificationsService.instance.cancel(
        reminderNotificationId(tripId),
      );
    }
    await _cancelOrphans(ref);
  });

  // Schedule notifications for any favorites that already exist at startup.
  _initializeFavoritesNotifications(ref);
});

Future<void> _initializeFavoritesNotifications(Ref ref) async {
  final favorites = ref.read(favoriteTripIdsProvider);
  for (final tripId in favorites) {
    await _scheduleDailyForTrip(ref, tripId);
  }
  await _cancelOrphans(ref);
}

/// Keeps only the notifications the two lists ask for.
Future<void> _cancelOrphans(Ref ref) async {
  final keep = <int>{
    for (final id in ref.read(favoriteTripIdsProvider)) dailyNotificationId(id),
    for (final id in ref.read(scheduledNotifTripIdsProvider).keys)
      reminderNotificationId(id),
  };
  await NotificationsService.instance.cancelAllExcept(keep);
}

Future<void> _scheduleDailyForTrip(Ref ref, String tripId) async {
  final stopTimes = await ref
      .read(tripRepositoryProvider)
      .getStopTimesForTrip(tripId);
  if (stopTimes.isEmpty) {
    // The trip left the timetable: don't keep reminding about it.
    await NotificationsService.instance.cancel(dailyNotificationId(tripId));
    return;
  }
  await NotificationsService.instance.scheduleDailyDepartureNotification(
    id: dailyNotificationId(tripId),
    tripId: tripId,
    trainNumber: tripId,
    departureMinutes: stopTimes.first.departureTime,
  );
}
