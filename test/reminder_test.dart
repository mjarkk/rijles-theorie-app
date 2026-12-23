import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/data/content.dart';
import 'package:rijles_app/services/reminder.dart';
import 'package:rijles_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  List<PlannedReminder> plan(
    DateTime now, {
    int minutes = 20 * 60,
    Set<String> active = const {},
    Set<String> frozen = const {},
    int freezes = 0,
  }) => planReminders(now: now, minutes: minutes, active: active, frozen: frozen, freezes: freezes);

  test('begint vandaag als er nog niets gedaan is en loopt twee weken door', () {
    final p = plan(DateTime(2026, 12, 23, 13));
    expect(p, hasLength(reminderDays));
    expect(p.first.at, '2026-12-23T20:00');
    expect(p.last.at, '2027-01-05T20:00');
  });

  test('slaat vandaag over na een ronde of als het tijdstip voorbij is', () {
    expect(plan(DateTime(2026, 12, 23, 13), active: {'2026-12-23'}).first.at, '2026-12-24T20:00');
    expect(plan(DateTime(2026, 12, 23, 20)).first.at, '2026-12-24T20:00');
    expect(plan(DateTime(2026, 12, 23, 19, 59)).first.at, '2026-12-23T20:00');
  });

  test('houdt hetzelfde tijdstip en elke dag precies één keer rond zomer- en wintertijd', () {
    for (final start in [DateTime(2026, 3, 27, 12), DateTime(2026, 10, 23, 12)]) {
      final p = plan(start, minutes: 7 * 60 + 5);
      expect(p.map((r) => r.at.split('T').last).toSet(), {'07:05'});
      expect(p.map((r) => r.at).toSet(), hasLength(reminderDays));
    }
  });

  test('de tekst klopt met de streak van die dag', () {
    final p = plan(DateTime(2026, 12, 23, 13), active: {'2026-12-21', '2026-12-22'}, freezes: 1);
    expect(p[0].text, 'Eén ronde en je streak staat op 3 dagen.');
    expect(p[1].text, startsWith('Pechhulp heeft je streak bewaard.'));
    expect(p[2].text, 'Een paar vragen is genoeg voor vandaag.');
  });

  group('sync', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('rijles/systeem');
    final sent = <List<Object?>>[];

    setUp(() {
      sent.clear();
      Reminder.debugSupported = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        sent.add(call.arguments as List<Object?>);
        return null;
      });
      addTearDown(() {
        Reminder.debugSupported = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      });
    });

    test('plant alleen opnieuw als er iets verandert dat ertoe doet', () async {
      SharedPreferences.setMockInitialValues({});
      final state = AppState(
        content: Content(units: const [], signs: const {}),
        prefs: await SharedPreferences.getInstance(),
        now: () => DateTime(2026, 12, 23, 13),
      );
      state.updateSettings((p) => p.reminderMinutes = 20 * 60);
      await Reminder.sync(state);
      expect(sent.single, hasLength(reminderDays));

      state.updateSettings((p) => p.dailyGoal = 60);
      await Reminder.sync(state);
      expect(sent, hasLength(1));

      state.updateSettings((p) => p.kmByDay['2026-12-23'] = 20);
      await Reminder.sync(state);
      expect((sent.last.first! as Map)['at'], '2026-12-24T20:00');

      state.updateSettings((p) => p.reminderMinutes = null);
      await Reminder.sync(state);
      expect(sent.last, isEmpty);
      expect(sent, hasLength(3));
    });
  });
}
