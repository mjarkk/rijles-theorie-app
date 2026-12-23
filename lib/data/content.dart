import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../models/course.dart';
import '../models/question.dart';

class SignInfo {
  const SignInfo({
    required this.code,
    required this.name,
    required this.category,
    String? short,
    this.hint = '',
    this.look = '',
    this.core = true,
    this.trainer = true,
    this.confusedWith = const [],
    this.avoid = const [],
  }) : short = short ?? name;

  final String code;

  /// Official wording where there is one: RVV 1990 and its bijlagen.
  final String name;

  /// Plain Dutch, used on buttons and captions.
  final String short;

  /// What it means for the driver, or how it differs from its look-alike.
  final String hint;

  /// What the picture shows without giving away the meaning, for screen readers.
  final String look;
  final String category;

  /// Core signs come first in the trainer.
  final bool core;
  final bool trainer;

  /// Preferred wrong options.
  final List<String> confusedWith;

  /// Signs whose meaning is also true for this picture (C6 also bars lorries, C7),
  /// but not necessarily the other way round.
  final List<String> avoid;

  /// What to call it in a question; all of these take "dit" and "welk".
  String get kind => switch (code.split('-').first) {
    'DB' => 'lampje',
    'AG' => 'gebaar',
    'VL' => 'verkeerslicht',
    'MTX' => 'teken',
    'OB' => 'onderbord',
    _ => _emissionPlate.hasMatch(code) ? 'onderbord' : 'bord',
  };

  /// Where it is laid down; null for lamps and signs outside the RVV.
  String? get source => switch (code.split('-')) {
    ['AG', final number] => 'RVV bijlage 2, aanwijzing $number',
    ['VL', 'voetganger', ...] => 'RVV art. 74',
    ['VL', 'bus'] => 'RVV art. 70',
    ['VL', ...] => 'RVV art. 68',
    ['MTX', ...] => 'RVV art. 73',
    ['OB', ...] => 'RVV art. 67',
    _ => switch (_rvvCode.stringMatch(code)) {
      final sign? => 'RVV bijlage 1, bord $sign',
      null => null,
    },
  };

  static final _emissionPlate = RegExp(r'^C22e\d');

  /// Leaves out our own additions: A1-30 and A1-30-ZB are both sign A1.
  static final _rvvCode = RegExp(r'^[A-L]\d+[a-z]?\d*(-0\d)?');

  factory SignInfo.fromJson(String code, Map<String, dynamic> j) => SignInfo(
    code: code,
    name: j['name'] as String,
    category: j['category'] as String,
    short: j['short'] as String?,
    hint: j['hint'] as String? ?? '',
    look: j['look'] as String? ?? '',
    core: j['core'] as bool? ?? true,
    trainer: j['trainer'] as bool? ?? true,
    confusedWith: (j['confusedWith'] as List? ?? const []).cast<String>(),
    avoid: (j['avoid'] as List? ?? const []).cast<String>(),
  );
}

extension SignLooks on Map<String, SignInfo> {
  /// For screen readers: the picture in words, without giving its meaning away.
  String lookOf(String code) => switch (this[code]?.look) {
    final String look when look.isNotEmpty => look,
    _ => 'bord $code',
  };
}

class Content {
  Content({required this.units, required this.signs})
    : _byId = {
        for (final u in units)
          for (final q in [...u.questions, ...u.examOnly]) q.id: (q, u),
      };

  final List<Unit> units;
  final Map<String, SignInfo> signs;
  final Map<String, (Question, Unit)> _byId;

  static const signPrefix = 'bord-';

  static Future<Content> load(AssetBundle bundle) async {
    Future<Map<String, dynamic>> json(String path) async =>
        jsonDecode(await bundle.loadString(path)) as Map<String, dynamic>;
    final units = await Future.wait([
      for (final id in unitIds)
        (
          json('assets/content/$id.json'),
          json('assets/content/examen_$id.json'),
        ).wait.then((files) => Unit.fromJson(files.$1, exam: files.$2)),
    ]);
    final signs = await json('assets/signs/signs.json');
    return Content(
      units: units,
      signs: {for (final e in signs.entries) e.key: SignInfo.fromJson(e.key, e.value as Map<String, dynamic>)},
    );
  }

  bool contains(String id) =>
      id.startsWith(signPrefix) ? signs.containsKey(id.substring(signPrefix.length)) : _byId.containsKey(id);

  /// Null for sign cards and for questions that no longer exist.
  Unit? unitOf(String id) => _byId[id]?.$2;

  Question? lessonOrExamQuestion(String id) => _byId[id]?.$1;

  /// Null when the question no longer exists in the current content.
  Question? question(String id, Random random) {
    if (!id.startsWith(signPrefix)) return lessonOrExamQuestion(id);
    final sign = signs[id.substring(signPrefix.length)];
    return sign == null ? null : signQuestion(sign, random);
  }

  List<SignInfo> get trainerSigns => signs.values.where((s) => s.trainer).toList();
  Iterable<String> get signCategories => {for (final s in trainerSigns) s.category};

  List<SignInfo> _wrongOptions(SignInfo sign, Random random, {required bool asPictures}) {
    bool fits(SignInfo s) =>
        s.code != sign.code &&
        s.short != sign.short &&
        !(asPictures ? s.avoid.contains(sign.code) : sign.avoid.contains(s.code));
    final pool = trainerSigns.where(fits).toList()..shuffle(random);
    final picked = <SignInfo>[];
    void take(Iterable<SignInfo> from, int max) {
      for (final s in from) {
        if (picked.length >= max) return;
        if (picked.every((p) => p.short != s.short)) picked.add(s);
      }
    }

    take([for (final c in sign.confusedWith) ?signs[c]].where(fits).toList()..shuffle(random), 2);
    take(pool.where((s) => s.category == sign.category && s.kind == sign.kind), 3);
    take(pool.where((s) => s.category == sign.category), 3);
    take(pool, 3);
    return picked;
  }

  /// Asks for the meaning of the picture, or the other way round when [reverse].
  Question signQuestion(SignInfo sign, Random random, {bool? reverse}) {
    final asPictures = reverse ?? random.nextInt(3) == 0;
    final wrong = _wrongOptions(sign, random, asPictures: asPictures);
    return ChoiceQuestion(
      id: '$signPrefix${sign.code}',
      prompt: asPictures ? 'Welk ${sign.kind} betekent ‘${sign.short}’?' : 'Wat betekent dit ${sign.kind}?',
      explanation: sign.hint.isEmpty ? '${sign.short}.' : sign.hint,
      source: sign.source,
      signs: asPictures ? const [] : [sign.code],
      scene: null,
      options: [sign, ...wrong].map((s) => asPictures ? s.code : s.short).toList(),
      answer: 0,
      optionSigns: asPictures,
    );
  }
}
