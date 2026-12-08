// Copyright (c) 2025 mnik-creator
// Licensed under MIT — see LICENSE file
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../config/live_config.dart';
import '../../core/helpers/locale_provider.dart';
import '../../core/models/trip.dart';
import '../../core/repositories/providers.dart';
import '../../l10n/app_localizations.dart';
import '../favorites/favorites_provider.dart';
import '../live/live_board.dart';
import '../live/live_models.dart';
import '../live/live_providers.dart';

/// Android home-screen widget "Départs", styled after the split-flap board
/// at Tunis station.
///
/// The app writes every favourite train (departure time at its first stop,
/// running-days bitmask, label) as JSON; the native provider
/// (`NextTrainWidgetProvider.kt`) picks the next departures itself, so the
/// widget stays right without the app running.
///
/// Live delays are written only while the app holds a fresh feed, with an
/// expiry (`until`). The widget lights its LIVE mark and shows delays only
/// before that moment, so it never presents old numbers as live.
class HomeWidgetService {
  /// 4×2 departure board and 2×2 next train; the user picks either one.
  static const androidProviders = [
    'com.tunisgo.tunis_go.NextTrainWidgetProvider',
    'com.tunisgo.tunis_go.NextTrainSmallWidgetProvider',
  ];
  static const kTrains = 'widget_trains';
  static const kTitle = 'widget_title';
  static const kEmpty = 'widget_empty';
  static const kTomorrow = 'widget_tomorrow';
  static const kDayNames = 'widget_day_names';
  static const kLabels = 'widget_labels';
  static const kLive = 'widget_live';

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Latest fresh live feed seen by [homeWidgetSyncProvider]; null when none.
  static LiveFeed? _feed;

  static Future<void> refresh(Ref ref) async {
    if (!_supported) return;
    try {
      final ids = ref.read(favoriteTripIdsProvider);
      final lang = ref.read(localeProvider).languageCode;
      final entries = await buildEntries(ref, ids, lang);
      final loc = lookupAppLocalizations(Locale(lang));

      await HomeWidget.saveWidgetData<String>(kTrains, jsonEncode(entries));
      await HomeWidget.saveWidgetData<String>(kTitle, loc.widget_board_title);
      await HomeWidget.saveWidgetData<String>(kEmpty, loc.widget_empty);
      await HomeWidget.saveWidgetData<String>(kTomorrow, loc.widget_tomorrow);
      await HomeWidget.saveWidgetData<String>(kDayNames, loc.widget_day_names);
      await HomeWidget.saveWidgetData<String>(
        kLabels,
        jsonEncode(labelsFor(loc, lang)),
      );
      await HomeWidget.saveWidgetData<String>(
        kLive,
        jsonEncode(liveSnapshot(entries, _feed)),
      );
      for (final provider in androidProviders) {
        await HomeWidget.updateWidget(qualifiedAndroidName: provider);
      }
    } catch (e) {
      debugPrint('HomeWidgetService.refresh failed: $e');
    }
  }

  /// Column headers and the board's second-language line, in the app's
  /// language. The board at Tunis station is bilingual (Arabic + French), so
  /// the second line is Arabic, or French when the app itself is in Arabic.
  @visibleForTesting
  static Map<String, String> labelsFor(AppLocalizations loc, String lang) => {
    'train': loc.widget_col_train,
    'dest': loc.widget_col_destination,
    'dep': loc.widget_col_departure,
    'live': loc.widget_live,
    'alt': lang == 'ar' ? 'DÉPARTS' : 'انطلاق القطارات',
    // 2×2 widget.
    'next': loc.widget_next,
    'altNext': lang == 'ar' ? 'PROCHAIN' : 'القطار القادم',
    'onTime': loc.live_on_time,
    'cancelled': loc.live_cancelled,
    // The native side puts the minutes in place of {m}.
    'delay': loc.widget_delay(0).replaceFirst('0', '{m}'),
  };

  @visibleForTesting
  static Future<List<Map<String, Object>>> buildEntries(
    Ref ref,
    Set<String> tripIds,
    String lang,
  ) async {
    final trips = ref.read(tripRepositoryProvider);
    final stations = ref.read(stationRepositoryProvider);
    final entries = <Map<String, Object>>[];

    for (final id in tripIds) {
      final trip = await trips.getTripById(id);
      final stops = await trips.getStopTimesForTrip(id);
      if (trip == null || stops.length < 2) continue;

      final ends = await stations.getStationsByIds([
        stops.first.stationId,
        stops.last.stationId,
      ]);
      if (ends.length < 2) continue;

      entries.add(entryFor(
        trip,
        departureMinutes: stops.first.departureTime,
        from: ends.first.localizedName(lang),
        to: ends.last.localizedName(lang),
        fromDbName: ends.first.nameFr,
      ));
    }
    return entries;
  }

  @visibleForTesting
  static Map<String, Object> entryFor(
    Trip trip, {
    required int departureMinutes,
    required String from,
    required String to,
    String fromDbName = '',
  }) =>
      {
        'id': trip.id,
        'number': trip.trainNumber,
        'from': from,
        'to': to,
        'dep': departureMinutes,
        'days': trip.serviceDays,
        // Used only to match the live feed; the native side ignores them.
        'code': trip.tripCode,
        'st': fromDbName,
      };

  /// Live status per favourite, keyed by entry id: `{'d': minutes}` for a
  /// train that is reporting (0 = on time), `{'x': 1}` for a cancellation.
  /// `until` (epoch ms) is when the feed stops counting as fresh, mirroring
  /// [LiveFeed.isStale]; 0 when there is no fresh feed. `enabled` is false in
  /// builds without the live feed, where the widget hides its LIVE mark.
  @visibleForTesting
  static Map<String, Object> liveSnapshot(
    List<Map<String, Object>> entries,
    LiveFeed? feed,
  ) {
    final at = feed?.generatedAt;
    final enabled = LiveConfig.isEnabled;
    if (feed == null || at == null) {
      return {'enabled': enabled, 'until': 0, 'trains': <String, Object>{}};
    }
    final index = indexByTrainKey(feed);
    final trains = <String, Object>{};
    for (final e in entries) {
      final code = e['code'] as String? ?? '';
      final station = e['st'] as String? ?? '';
      final dep = e['dep'] as int? ?? -1;
      if (code.isEmpty || station.isEmpty || dep < 0) continue;
      final call = matchTimetableRow(
        index,
        tripCode: code,
        dbStationName: station,
        plannedHhmm: _hhmm(dep),
      );
      if (call == null) continue;
      if (call.isCancelled) {
        trains['${e['id']}'] = {'x': 1};
      } else if (call.hasLiveDelay) {
        trains['${e['id']}'] = {'d': call.delayMinutes};
      }
    }

    var until = at.add(LiveConfig.maxAge);
    final next = feed.nextAt;
    if (next != null) {
      final late = next.add(LiveConfig.maxAge - const Duration(minutes: 1));
      if (late.isAfter(until)) until = late;
    }
    return {
      'enabled': enabled,
      'until': until.millisecondsSinceEpoch,
      'trains': trains,
    };
  }

  static String _hhmm(int minutes) {
    final m = minutes % (24 * 60);
    return '${(m ~/ 60).toString().padLeft(2, '0')}:'
        '${(m % 60).toString().padLeft(2, '0')}';
  }
}

/// Keeps the widget in sync with favourites, language and — while the app is
/// in the foreground — the live feed. Read once at startup.
final homeWidgetSyncProvider = Provider<void>((ref) {
  ref.listen<Set<String>>(
    favoriteTripIdsProvider,
    (_, _) => HomeWidgetService.refresh(ref),
  );
  ref.listen<Locale>(localeProvider, (_, _) => HomeWidgetService.refresh(ref));

  // Follow the feed only in the foreground: listening keeps it polling, and
  // the widget must not claim "live" for data the app is no longer fetching.
  ProviderSubscription<LiveFeed?>? live;
  void follow() {
    if (!LiveConfig.isEnabled || live != null) return;
    live = ref.listen<LiveFeed?>(freshLiveFeedProvider, (_, feed) {
      HomeWidgetService._feed = feed;
      HomeWidgetService.refresh(ref);
    });
  }

  void unfollow() {
    live?.close();
    live = null;
  }

  final lifecycle = AppLifecycleListener(onResume: follow, onPause: unfollow);
  ref.onDispose(() {
    unfollow();
    lifecycle.dispose();
  });
  follow();
  HomeWidgetService.refresh(ref);
});
