import 'dart:convert';
import 'dart:io';

import 'package:rijles_app/models/course.dart';
import 'package:rijles_app/models/question.dart';
import 'package:rijles_app/models/scene.dart';
import 'package:rijles_app/state/session.dart';

/// Usage: dart run tool/validate.dart [unit_id ...]
///
/// Errors fail the run. Hints ("let op") point at questions that can be guessed
/// from their form or that look like another one; add --strikt to fail on those.
void main(List<String> args) {
  final strict = args.contains('--strikt');
  final ids = args.where((a) => !a.startsWith('--')).toList();
  final checked = ids.isEmpty ? unitIds : ids;
  final errors = <String>[];
  final hints = <String>[];

  final signs = (jsonDecode(File('assets/signs/signs.json').readAsStringSync()) as Map).cast<String, dynamic>();
  signs.forEach((code, info) {
    if (!File('assets/signs/$code.png').existsSync()) errors.add('bord $code: plaatje ontbreekt');
    final refs = [...?(info as Map)['confusedWith'] as List?, ...?info['avoid'] as List?];
    for (final other in refs) {
      if (!signs.containsKey(other)) errors.add('bord $code verwijst naar onbekend bord $other');
    }
  });

  final retired = File('tool/vervallen_ids.txt').readAsLinesSync().where((l) => l.isNotEmpty && !l.startsWith('#'));
  final seen = <String>{};
  final all = <(Question, String)>[];

  // Duplicates are searched over the whole course, also when one unit is checked.
  for (final id in unitIds) {
    final report = checked.contains(id);
    final Unit unit;
    try {
      Map<String, dynamic> read(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
      unit = Unit.fromJson(read('assets/content/$id.json'), exam: read('assets/content/examen_$id.json'));
    } on Object catch (e) {
      if (report) errors.add('$id: $e');
      continue;
    }
    for (final q in [...unit.questions, ...unit.examOnly]) {
      all.add((q, id));
    }
    if (!report) continue;

    if (unit.id != id) errors.add('$id: hoofdstuk-id is "${unit.id}"');
    void signCheck(String where, Iterable<String> codes) {
      for (final s in codes) {
        if (!signs.containsKey(s)) errors.add('$where: onbekend bord $s');
      }
    }

    void idCheck(String qid, String prefix) {
      if (!seen.add(qid)) errors.add('dubbele id $qid');
      if (retired.contains(qid)) errors.add('id $qid is vervallen en mag niet terugkomen');
      if (!qid.startsWith(prefix)) errors.add('id $qid moet beginnen met "$prefix"');
    }

    for (final lesson in unit.lessons) {
      idCheck(lesson.id, '$id-');
      if (lesson.questions.length < 8 || lesson.questions.length > 12) errors.add('${lesson.id}: 8-12 vragen per les');
      if (lesson.tips.isEmpty) errors.add('${lesson.id}: geen uitleg (tips)');
      signCheck('${lesson.id} tips', lesson.tips.expand((t) => t.allSigns));
      for (final q in lesson.questions) {
        idCheck(q.id, '${lesson.id}-');
        signCheck(q.id, q.allSigns);
        hints.addAll(_guessable(q));
      }
    }
    for (final q in unit.examOnly) {
      idCheck(q.id, 'examen-$id-');
      signCheck(q.id, q.allSigns);
      if (q is MatchQuestion) errors.add('${q.id}: koppel komt niet voor op het examen');
      hints.addAll(_guessable(q));
    }
    stdout.writeln(
      '$id: ${unit.lessons.length} lessen, ${unit.questions.length} vragen, ${unit.examOnly.length} examenvragen',
    );
  }

  for (var i = 0; i < all.length; i++) {
    for (var j = i + 1; j < all.length; j++) {
      final (a, unitA) = all[i];
      final (b, unitB) = all[j];
      if (!checked.contains(unitA) && !checked.contains(unitB)) continue;
      if (_alike(a, b)) hints.add('${a.id} lijkt op ${b.id}');
    }
  }

  errors.forEach(stderr.writeln);
  for (final h in hints) {
    stdout.writeln('let op: $h');
  }
  stdout.writeln('${all.length} vragen in totaal, ${errors.length} fouten, ${hints.length} aandachtspunten');
  if (errors.isNotEmpty || (strict && hints.isNotEmpty)) exitCode = 1;
}

Iterable<String> _guessable(Question q) sync* {
  if (q is! ChoiceQuestion || q.optionSigns) return;
  final right = q.options[q.answer];
  final wrong = [
    for (final (i, o) in q.options.indexed)
      if (i != q.answer) o,
  ];
  final longest = wrong.map((o) => o.length).reduce((a, b) => a > b ? a : b);
  if (right.length > 25 && right.length >= longest * 1.4) yield '${q.id}: het goede antwoord is opvallend lang';
  if (wrong.length > 1 && !right.contains(' want ') && wrong.every((o) => o.contains(' want '))) {
    yield '${q.id}: alleen de foute antwoorden hebben "want"';
  }
}

final _word = RegExp(r'[a-z0-9]{3,}');
Set<String> _words(String s) => _word.allMatches(s.toLowerCase()).map((m) => m[0]!).toSet();

/// Same rule asked twice: most words of question plus right answer in common.
bool _alike(Question a, Question b) {
  if ((a.scene == null) != (b.scene == null)) return false;
  if (a.scene case final scene?) return _drawing(scene) == _drawing(b.scene!);
  if (a.runtimeType != b.runtimeType) return false;
  final wa = _words('${a.prompt} ${correctAnswerText(a)}');
  final wb = _words('${b.prompt} ${correctAnswerText(b)}');
  if (wa.length < 5 || wb.length < 5) return false;
  return wa.intersection(wb).length / wa.union(wb).length >= 0.6 && _sameSigns(a, b);
}

/// The situation as text, turned so that the learner always comes from the south.
String _drawing(Scene s) {
  final own = s.actors.where((a) => a.id == 'jij').firstOrNull?.from ?? Arm.z;
  final turn = Arm.z.index - own.index;
  String arm(Arm? a) => a == null ? '-' : Arm.values[(a.index + turn) % 4].name;
  final parts = [
    s.type.name,
    ...[for (final a in s.arms) arm(a)]..sort(),
    ...[
      for (final a in s.actors)
        '${a.id == 'jij'}${a.kind.name}${arm(a.from)}${arm(a.to)}${arm(a.ring)}${a.lane}${a.toLane}${a.oncoming}${a.leftSide}',
    ]..sort(),
    ...[for (final x in s.signs) '${x.code}${arm(x.arm)}']..sort(),
    ...[for (final x in s.markings) '${x.kind.name}${arm(x.arm)}']..sort(),
    ...[for (final x in s.lights) '${x.color.name}${arm(x.arm)}']..sort(),
    ...[for (final x in s.unpaved) 'zand${arm(x)}']..sort(),
    '${s.lanes}${s.oncomingLanes}${s.line.name}${s.centerLine.name}${s.shoulder}${s.cycleLane}',
  ];
  return parts.join('|');
}

bool _sameSigns(Question a, Question b) {
  final sa = a.allSigns.toSet();
  final sb = b.allSigns.toSet();
  return sa.length == sb.length && sa.containsAll(sb);
}
