import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../state/streak.dart';

/// Unless the app is opened, reminders stop by themselves after this many days.
const reminderDays = 14;

/// [at] is wall-clock time without a zone ("2026-12-24T20:00"): the phone turns
/// it into a moment, so 20:00 stays 20:00 after travelling or a DST change.
typedef PlannedReminder = ({String at, String title, String text});

List<PlannedReminder> planReminders({
  required DateTime now,
  required int minutes,
  required Set<String> active,
  required Set<String> frozen,
  required int freezes,
}) {
  final today = dayKey(now);
  final time = '${'${minutes ~/ 60}'.padLeft(2, '0')}:${'${minutes % 60}'.padLeft(2, '0')}';
  final skipToday = active.contains(today) || now.hour * 60 + now.minute >= minutes;
  return [
    for (var i = 0; i < reminderDays; i++)
      if (addDays(today, i + (skipToday ? 1 : 0)) case final day)
        (at: '${day}T$time', title: 'Tijd voor een rondje?', text: _text(day, active, frozen, freezes)),
  ];
}

/// Describes the streak as it will be on [day] if nothing is done before then.
String _text(String day, Set<String> active, Set<String> frozen, int freezes) {
  final rescued = daysToFreeze(day, active, frozen, freezes);
  final streak = streakOn(day, active, {...frozen, ...rescued});
  if (streak == 0) return 'Een paar vragen is genoeg voor vandaag.';
  if (rescued.isNotEmpty) return 'Pechhulp heeft je streak bewaard. Eén ronde en hij staat op ${streak + 1} dagen.';
  return 'Eén ronde en je streak staat op ${streak + 1} dagen.';
}

/// Daily local notification while the streak still has to be kept.
abstract final class Reminder {
  static const _channel = MethodChannel('rijles/systeem');

  @visibleForTesting
  static bool? debugSupported;
  static Object? _planned;

  /// False where notifications cannot be scheduled, such as web and Linux.
  static bool get supported => debugSupported ?? (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  /// Asks the system for permission. True when reminders may be shown.
  static Future<bool> requestPermission() async =>
      supported && (await _channel.invokeMethod<bool>('requestPermission') ?? false);

  /// Plans the coming reminders. Cheap to call after every change: the system
  /// is only involved when something that matters to them is different.
  static Future<void> sync(AppState state) async {
    if (!supported) return;
    final p = state.progress;
    final basis = (state.today, p.reminderMinutes, state.activeToday, state.streak, p.freezes);
    if (basis == _planned) return;
    _planned = basis;
    final plan = switch (p.reminderMinutes) {
      null => const <PlannedReminder>[],
      final minutes => planReminders(
        now: state.now(),
        minutes: minutes,
        active: p.activeDays,
        frozen: p.frozenDays,
        freezes: p.freezes,
      ),
    };
    try {
      await _channel.invokeMethod<void>('plan', [
        for (final r in plan) {'at': r.at, 'title': r.title, 'text': r.text},
      ]);
    } on PlatformException catch (error, stack) {
      _planned = null;
      FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack, library: 'herinnering'));
    }
  }
}
