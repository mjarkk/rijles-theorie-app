import 'dart:math';

import '../models/course.dart';
import '../models/question.dart';

bool isCorrect(Question q, Object? answer) => switch (q) {
  ChoiceQuestion() => answer == q.answer,
  YesNoQuestion() => answer == q.answer,
  MultiQuestion() => answer is Set<int> && answer.length == q.answers.length && answer.containsAll(q.answers),
  NumberQuestion() => answer == q.answer,
  OrderQuestion() => answer is List<String> && answer.join('\n') == q.items.join('\n'),
  HotspotQuestion() => answer == q.answer,
  // The matching widget reports whether every pair was found without a miss.
  MatchQuestion() => answer == true,
};

String actorName(String id) => id == 'jij' ? 'Jij' : id;

String correctAnswerText(Question q, {String Function(String code)? signName}) => switch (q) {
  ChoiceQuestion(optionSigns: true) => signName?.call(q.options[q.answer]) ?? 'bord ${q.options[q.answer]}',
  ChoiceQuestion() => q.options[q.answer],
  YesNoQuestion() => q.answer ? 'Ja' : 'Nee',
  MultiQuestion() => (q.answers.toList()..sort()).map((i) => q.options[i]).join(' • '),
  NumberQuestion() => '${formatNumber(q.answer)} ${q.unit}'.trim(),
  OrderQuestion() => [for (final (i, s) in q.items.indexed) '${i + 1}. $s'].join('  '),
  HotspotQuestion() => actorName(q.answer),
  MatchQuestion() => q.pairs.where((p) => p.left != null).map((p) => '${p.left} → ${p.right}').join(' • '),
};

String formatNumber(num n) => n.toString().replaceAll('.', ',');

num? parseNumber(String text) => num.tryParse(text.trim().replaceAll(',', '.'));

/// Answers as JSON values and back, so a running exam survives an app kill.
Object encodeAnswer(Object answer) => answer is Set<int> ? answer.toList() : answer;

Object? decodeAnswer(Question q, Object? json) => switch ((q, json)) {
  (ChoiceQuestion(), final int v) => v,
  (YesNoQuestion(), final bool v) => v,
  (NumberQuestion(), final num v) => v,
  (HotspotQuestion(), final String v) => v,
  (MultiQuestion(), final List<dynamic> v) => v.cast<int>().toSet(),
  (OrderQuestion(), final List<dynamic> v) => v.cast<String>().toList(),
  _ => null,
};

/// Wrong answers go back to the end of the queue until they are right once.
class Session {
  Session(List<Question> questions, {this.startedOn = ''}) : _queue = [...questions], total = questions.length;

  final List<Question> _queue;
  final int total;

  /// Day key; a round that runs past midnight may still count for this day.
  final String startedOn;
  final Map<String, bool> firstTry = {};

  /// Questions that were due for repetition when answered.
  var reviewed = 0;
  var _solved = 0;

  bool get done => _queue.isEmpty;
  Question get current => _queue.first;
  double get fraction => total == 0 ? 1 : _solved / total;
  bool get isRetry => firstTry.containsKey(current.id);
  int get firstTryCorrect => firstTry.values.where((ok) => ok).length;
  int get percent => total == 0 ? 0 : (100 * firstTryCorrect / total).round();

  void submit({required bool correct}) {
    final q = _queue.removeAt(0);
    firstTry.putIfAbsent(q.id, () => correct);
    if (correct) {
      _solved++;
    } else {
      _queue.add(q);
    }
  }
}

/// Fresh exam-only questions per unit; the rest of each unit's share comes from
/// known material, so the pool of new questions lasts for several exams.
const _freshPerUnit = 4;

/// Spreads the exam over all units. Matching is left out: CBR has no such type.
/// Questions in [recent] exams are only used when nothing else is left.
List<Question> pickExam(
  List<Unit> units,
  int count,
  Random random, {
  bool Function(String id)? seen,
  Set<String> recent = const {},
}) {
  final pools = <List<Question>>[];
  for (final u in units) {
    final fresh = u.examOnly.where((q) => !(seen?.call(q.id) ?? false)).toList()..shuffle(random);
    final first = fresh.take(_freshPerUnit).toList();
    final rest = [...u.questions, ...u.examOnly].where((q) => q is! MatchQuestion && !first.contains(q)).toList()
      ..shuffle(random);
    pools.add([...first, ...rest.where((q) => !recent.contains(q.id)), ...rest.where((q) => recent.contains(q.id))]);
  }
  pools.shuffle(random);
  final picked = <Question>[];
  for (var round = 0; picked.length < count && pools.any((p) => round < p.length); round++) {
    for (final pool in pools) {
      if (picked.length < count && round < pool.length) picked.add(pool[round]);
    }
  }
  return picked..shuffle(random);
}
