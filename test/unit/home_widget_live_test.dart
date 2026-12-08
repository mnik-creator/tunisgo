// Copyright (c) 2025 mnik-creator
// Licensed under MIT — see LICENSE file
import 'package:flutter_test/flutter_test.dart';
import 'package:tunis_go/features/live/live_models.dart';
import 'package:tunis_go/features/widget/home_widget_service.dart';
import 'package:tunis_go/l10n/app_localizations.dart';
import 'dart:ui';

Map<String, Object> _entry(String id, String code, String station, int dep) =>
    {'id': id, 'code': code, 'st': station, 'dep': dep};

void main() {
  final generated = DateTime.utc(2026, 12, 7, 6, 10);
  final feed = LiveFeed.fromJson({
    'generatedAt': generated.toIso8601String(),
    'trains': [
      {
        'id': 'a', 'num': '205', 'status': 'EN_ROUTE', 'delay': 6,
        'stops': [
          {'n': 'Tunis Ville', 'pd': '07:00', 'ad': '07:06'},
          {'n': 'Jebel Jelloud', 'pd': '07:05', 'fa': '07:11'},
          {'n': 'Erriadh', 'pa': '07:40'},
        ],
      },
      {
        'id': 'c', 'num': '0608069', 'status': 'CANCELLED',
        'stops': [
          {'n': 'Tunis Ville', 'pd': '10:00'},
          {'n': 'Le Kef', 'pa': '13:00'},
        ],
      },
      {
        'id': 'd', 'num': '301', 'status': 'NOT_STARTED',
        'stops': [
          {'n': 'Tunis Ville', 'pd': '12:00'},
          {'n': 'Sousse', 'pa': '14:00'},
        ],
      },
    ],
  });

  test('delays, cancellations and on-time only for trains that report', () {
    final snap = HomeWidgetService.liveSnapshot([
      _entry('t1', 'ligne_a_tunis_erriadh_205', 'Jebel Jelloud', 7 * 60 + 5),
      _entry('t2', 'mainlines_6-8/69', 'Tunis', 10 * 60),
      _entry('t3', 'grandes_lignes_sahel_301', 'Tunis', 12 * 60),
      _entry('t4', 'ligne_a_tunis_erriadh_999', 'Tunis', 8 * 60),
    ], feed);
    final trains = snap['trains']! as Map<String, Object>;
    expect(trains['t1'], {'d': 6});
    expect(trains['t2'], {'x': 1});
    expect(trains.containsKey('t3'), isFalse, reason: 'not started: no evidence');
    expect(trains.containsKey('t4'), isFalse, reason: 'not in the feed');
  });

  test('live expires with the feed, not with the write', () {
    final snap = HomeWidgetService.liveSnapshot(const [], feed);
    expect(
      snap['until'],
      generated.add(const Duration(minutes: 5)).millisecondsSinceEpoch,
    );
  });

  test('quiet nights: the announced next poll extends freshness', () {
    final night = LiveFeed.fromJson({
      'generatedAt': generated.toIso8601String(),
      'nextAt': generated.add(const Duration(minutes: 15)).toIso8601String(),
      'trains': const [],
    });
    expect(
      HomeWidgetService.liveSnapshot(const [], night)['until'],
      generated.add(const Duration(minutes: 19)).millisecondsSinceEpoch,
    );
  });

  test('no feed: LIVE off', () {
    final snap = HomeWidgetService.liveSnapshot(const [], null);
    expect(snap['until'], 0);
    expect(snap['trains'], isEmpty);
  });

  test('labels follow the app language; second line is the other board language', () {
    final ru = HomeWidgetService.labelsFor(
      lookupAppLocalizations(const Locale('ru')), 'ru');
    expect(ru['train'], 'Поезд');
    expect(ru['live'], 'Онлайн');
    expect(ru['alt'], 'انطلاق القطارات');

    final ar = HomeWidgetService.labelsFor(
      lookupAppLocalizations(const Locale('ar')), 'ar');
    expect(ar['dest'], 'الوجهة');
    expect(ar['alt'], 'DÉPARTS');
    expect(ar['altNext'], 'PROCHAIN');
    expect(ar['delay'], '+{m} د');
  });

  test('2x2 labels: delay template keeps the {m} slot for the native side', () {
    final fr = HomeWidgetService.labelsFor(
      lookupAppLocalizations(const Locale('fr')), 'fr');
    expect(fr['next'], 'Prochain');
    expect(fr['onTime'], "À l'heure");
    expect(fr['delay'], '+{m} min');
  });
}
