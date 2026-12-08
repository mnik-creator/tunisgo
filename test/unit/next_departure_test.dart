// Copyright (c) 2025 mnik-creator
// Licensed under MIT — see LICENSE file
import 'package:flutter_test/flutter_test.dart';
import 'package:tunis_go/core/models/trip.dart';
import 'package:tunis_go/core/widgets/trip_result_card.dart';

Trip _trip(int dep, {int days = 0x7F}) => Trip(
  id: '1',
  lineId: '1',
  trainNumber: '1',
  fullTrainNumber: '1',
  departureTime: dep,
  arrivalTime: dep + 30,
  serviceDays: days,
  trainType: 'REGULAR',
);

void main() {
  // Monday 7 Dec 2026, 10:00.
  final now = DateTime(2026, 12, 7, 10);

  test('a picked date counts to that day, even if the train left', () {
    expect(
      nextDepartureAt(_trip(9 * 60), DateTime(2026, 12, 7), now),
      DateTime(2026, 12, 7, 9),
    );
  });

  test('any day: today when still ahead', () {
    expect(
      nextDepartureAt(_trip(11 * 60), null, now),
      DateTime(2026, 12, 7, 11),
    );
  });

  test('any day: skips days the train does not run', () {
    // Sunday only (bit 6); today is Monday, 9:00 already passed.
    expect(
      nextDepartureAt(_trip(9 * 60, days: 0x40), null, now),
      DateTime(2026, 12, 13, 9),
    );
  });

  test('never runs: null', () {
    expect(nextDepartureAt(_trip(9 * 60, days: 0), null, now), isNull);
  });
}
