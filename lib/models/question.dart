import 'scene.dart';

sealed class Question {
  Question({
    required this.id,
    required this.prompt,
    required this.explanation,
    required this.source,
    required this.signs,
    required this.scene,
  });

  final String id;
  final String prompt;
  final String explanation;

  /// Legal or official reference, e.g. "RVV art. 15".
  final String? source;
  final List<String> signs;
  final Scene? scene;

  /// Sign codes used anywhere in the question, so assets can be checked.
  Iterable<String> get allSigns => [...signs, ...?scene?.signs.map((s) => s.code)];

  static const _common = {'id', 'type', 'prompt', 'explanation', 'source', 'signs', 'scene'};

  factory Question.fromJson(Map<String, dynamic> j) {
    final id = j['id'] as String? ?? '?';
    try {
      final q = _parse(j, id);
      if (q.prompt.trim().isEmpty || q.explanation.trim().isEmpty) throw const FormatException('lege tekst');
      return q;
    } on FormatException catch (e) {
      throw FormatException('vraag $id: ${e.message}');
    } on TypeError catch (e) {
      throw FormatException('vraag $id: ontbrekend of verkeerd veld ($e)');
    }
  }

  static Question _parse(Map<String, dynamic> j, String id) {
    final prompt = j['prompt'] as String;
    final explanation = j['explanation'] as String;
    final source = j['source'] as String?;
    final signs = (j['signs'] as List? ?? const []).cast<String>();
    final scene = j['scene'] == null ? null : Scene.fromJson(j['scene'] as Map<String, dynamic>);
    void keys(Set<String> own) => checkKeys(j, {..._common, ...own}, 'vraag');

    switch (j['type']) {
      case 'keuze':
        keys({'options', 'answer', 'optionSigns'});
        final optionSigns = j['optionSigns'] as bool? ?? false;
        final options = (j['options'] as List).cast<String>();
        final answer = j['answer'] as int;
        _need(options.length >= 2 && options.length <= 4, '2-4 opties');
        _need(options.toSet().length == options.length, 'dubbele opties');
        _need(answer >= 0 && answer < options.length, 'answer buiten bereik');
        return ChoiceQuestion(
          id: id,
          prompt: prompt,
          explanation: explanation,
          source: source,
          signs: signs,
          scene: scene,
          options: options,
          answer: answer,
          optionSigns: optionSigns,
        );
      case 'janee':
        keys({'answer'});
        return YesNoQuestion(
          id: id,
          prompt: prompt,
          explanation: explanation,
          source: source,
          signs: signs,
          scene: scene,
          answer: j['answer'] as bool,
        );
      case 'meerdere':
        keys({'options', 'answers'});
        final options = (j['options'] as List).cast<String>();
        final answers = (j['answers'] as List).cast<int>().toSet();
        _need(options.length >= 3 && options.length <= 5, '3-5 opties');
        _need(answers.isNotEmpty && answers.every((a) => a >= 0 && a < options.length), 'answers buiten bereik');
        return MultiQuestion(
          id: id,
          prompt: prompt,
          explanation: explanation,
          source: source,
          signs: signs,
          scene: scene,
          options: options,
          answers: answers,
        );
      case 'getal':
        keys({'answer', 'unit'});
        final answer = j['answer'] as num;
        _need(answer >= 0, 'getal moet positief zijn');
        return NumberQuestion(
          id: id,
          prompt: prompt,
          explanation: explanation,
          source: source,
          signs: signs,
          scene: scene,
          answer: answer,
          unit: j['unit'] as String? ?? '',
        );
      case 'volgorde':
        keys({'items'});
        final items = (j['items'] as List).cast<String>();
        _need(items.length >= 2 && items.length <= 5 && items.toSet().length == items.length, '2-5 unieke items');
        return OrderQuestion(
          id: id,
          prompt: prompt,
          explanation: explanation,
          source: source,
          signs: signs,
          scene: scene,
          items: items,
        );
      case 'hotspot':
        keys({'answer'});
        final answer = j['answer'] as String;
        _need(scene != null && scene.actors.any((a) => a.id == answer), 'hotspot vraagt een scene met actor "$answer"');
        _need(scene!.actors.length >= 2, 'hotspot vraagt minstens 2 actors');
        return HotspotQuestion(
          id: id,
          prompt: prompt,
          explanation: explanation,
          source: source,
          signs: signs,
          scene: scene,
          answer: answer,
        );
      case 'koppel':
        keys({'pairs'});
        final pairs = [
          for (final p in (j['pairs'] as List).cast<Map<String, dynamic>>())
            MatchPair(sign: p['sign'] as String?, left: p['left'] as String?, right: p['right'] as String),
        ];
        _need(pairs.length >= 3 && pairs.length <= 5, '3-5 paren');
        _need(pairs.every((p) => (p.sign == null) != (p.left == null)), 'paar heeft precies één van sign/left');
        _need(pairs.map((p) => p.right).toSet().length == pairs.length, 'dubbele rechterkant');
        _need(pairs.map((p) => p.key).toSet().length == pairs.length, 'dubbele linkerkant');
        return MatchQuestion(
          id: id,
          prompt: prompt,
          explanation: explanation,
          source: source,
          signs: signs,
          scene: scene,
          pairs: pairs,
        );
      default:
        throw FormatException('onbekend type "${j['type']}"');
    }
  }

  static void _need(bool ok, String message) {
    if (!ok) throw FormatException(message);
  }
}

class ChoiceQuestion extends Question {
  ChoiceQuestion({
    required super.id,
    required super.prompt,
    required super.explanation,
    required super.source,
    required super.signs,
    required super.scene,
    required this.options,
    required this.answer,
    this.optionSigns = false,
  });
  final List<String> options;
  final int answer;

  /// The options are sign codes to be drawn instead of text.
  final bool optionSigns;

  @override
  Iterable<String> get allSigns => [...super.allSigns, if (optionSigns) ...options];
}

class YesNoQuestion extends Question {
  YesNoQuestion({
    required super.id,
    required super.prompt,
    required super.explanation,
    required super.source,
    required super.signs,
    required super.scene,
    required this.answer,
  });
  final bool answer;
}

class MultiQuestion extends Question {
  MultiQuestion({
    required super.id,
    required super.prompt,
    required super.explanation,
    required super.source,
    required super.signs,
    required super.scene,
    required this.options,
    required this.answers,
  });
  final List<String> options;
  final Set<int> answers;
}

class NumberQuestion extends Question {
  NumberQuestion({
    required super.id,
    required super.prompt,
    required super.explanation,
    required super.source,
    required super.signs,
    required super.scene,
    required this.answer,
    required this.unit,
  });
  final num answer;
  final String unit;
}

class OrderQuestion extends Question {
  OrderQuestion({
    required super.id,
    required super.prompt,
    required super.explanation,
    required super.source,
    required super.signs,
    required super.scene,
    required this.items,
  });

  /// In the correct order; the UI shuffles them.
  final List<String> items;
}

class HotspotQuestion extends Question {
  HotspotQuestion({
    required super.id,
    required super.prompt,
    required super.explanation,
    required super.source,
    required super.signs,
    required super.scene,
    required this.answer,
  });
  final String answer;
}

class MatchPair {
  MatchPair({this.sign, this.left, required this.right});
  final String? sign;
  final String? left;
  final String right;
  String get key => sign ?? left!;
}

class MatchQuestion extends Question {
  MatchQuestion({
    required super.id,
    required super.prompt,
    required super.explanation,
    required super.source,
    required super.signs,
    required super.scene,
    required this.pairs,
  });
  final List<MatchPair> pairs;

  @override
  Iterable<String> get allSigns => [...super.allSigns, for (final p in pairs) ?p.sign];
}
