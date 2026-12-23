/// Days are keyed by local calendar date ("2026-12-23"). Arithmetic runs on
/// UTC midnights so a 23- or 25-hour DST day never shifts the date.
String dayKey(DateTime local) =>
    '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';

DateTime _utcDay(String key) {
  final p = key.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]);
}

String addDays(String key, int days) => dayKey(_utcDay(key).add(Duration(days: days)));

int daysBetween(String from, String to) => _utcDay(to).difference(_utcDay(from)).inDays;

const maxFreezes = 2;
const freezeEvery = 7;

/// Consecutive active days up to [today]. Today not being done yet does not
/// break the streak; frozen days bridge a gap without adding to the count.
int streakOn(String today, Set<String> active, Set<String> frozen) {
  var day = active.contains(today) ? today : addDays(today, -1);
  var count = 0;
  while (active.contains(day) || frozen.contains(day)) {
    if (active.contains(day)) count++;
    day = addDays(day, -1);
  }
  return count;
}

int longestStreak(Set<String> active, Set<String> frozen) {
  var best = 0;
  var run = 0;
  String? previous;
  for (final day in {...active, ...frozen}.toList()..sort()) {
    if (previous == null || addDays(previous, 1) != day) run = 0;
    if (active.contains(day)) run++;
    if (run > best) best = run;
    previous = day;
  }
  return best;
}

/// Missed days that [freezes] can cover, or empty when the gap is too long:
/// spending freezes on a streak that is lost anyway would waste them.
List<String> daysToFreeze(String today, Set<String> active, Set<String> frozen, int freezes) {
  final past = {...active, ...frozen}.where((d) => d.compareTo(today) < 0);
  if (past.isEmpty) return const [];
  final last = past.reduce((a, b) => a.compareTo(b) > 0 ? a : b);
  final missed = daysBetween(last, today) - 1;
  if (missed <= 0 || missed > freezes || streakOn(last, active, frozen) == 0) return const [];
  return [for (var i = 1; i <= missed; i++) addDays(last, i)];
}
