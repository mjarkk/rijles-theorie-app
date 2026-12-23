import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/state/streak.dart';

void main() {
  const today = '2026-12-23';

  test('telt aaneengesloten dagen tot en met vandaag', () {
    expect(streakOn(today, {'2026-12-21', '2026-12-22', today}, {}), 3);
  });

  test('blijft staan zolang vandaag nog kan', () {
    expect(streakOn(today, {'2026-12-21', '2026-12-22'}, {}), 2);
  });

  test('is nul na een gemiste dag', () {
    expect(streakOn(today, {'2026-12-20', '2026-12-21'}, {}), 0);
  });

  test('bevroren dag overbrugt maar telt niet mee', () {
    expect(streakOn(today, {'2026-12-20', '2026-12-22'}, {'2026-12-21'}), 2);
  });

  test('loopt door over zomertijd, wintertijd en jaarwisseling', () {
    expect(addDays('2026-03-29', 1), '2026-03-30');
    expect(addDays('2026-10-25', 1), '2026-10-26');
    expect(addDays('2026-12-31', 1), '2027-01-01');
    expect(streakOn('2027-01-01', {'2026-12-31', '2027-01-01'}, {}), 2);
  });

  test('pechhulp dekt precies de gemiste dagen', () {
    expect(daysToFreeze(today, {'2026-12-21'}, {}, 1), ['2026-12-22']);
    expect(daysToFreeze(today, {'2026-12-20'}, {}, 2), ['2026-12-21', '2026-12-22']);
  });

  test('pechhulp wordt niet verspild', () {
    expect(daysToFreeze(today, {'2026-12-19'}, {}, 2), isEmpty);
    expect(daysToFreeze(today, {'2026-12-22'}, {}, 2), isEmpty);
    expect(daysToFreeze(today, {}, {}, 2), isEmpty);
  });

  test('langste streak', () {
    expect(longestStreak({'2026-12-01', '2026-12-02', '2026-12-03', '2026-12-10'}, {}), 3);
  });
}
