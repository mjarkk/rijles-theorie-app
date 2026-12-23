import 'dart:math';

import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/question.dart';
import '../state/app_state.dart';
import '../state/exam_draft.dart';
import '../state/progress.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/question_view.dart';
import 'lesson.dart';

/// Three mock exams in a row from this score on leave room for a bad day.
const readyMark = 47;
const readyExams = 3;

/// [exams] with the latest last.
String examAdvice(List<ExamResult> exams) {
  final ready = exams.reversed.takeWhile((e) => e.correct >= readyMark).length;
  if (ready >= readyExams) {
    return 'Je haalde $readyExams keer op rij $readyMark of meer. Dit is een goed moment om je examen te plannen.';
  }
  if (ready > 0) {
    return 'Sterk. Nog ${readyExams - ready} keer op rij $readyMark of meer, dan kun je je examen met een gerust hart plannen.';
  }
  if (exams.last.passed) {
    return 'Net binnen. Met $examPassMark tot ${readyMark - 1} goed is het bij het echte examen kop of munt. '
        'Plan het pas na $readyExams proefexamens met $readyMark of meer.';
  }
  return 'Oefen eerst je zwakste onderwerp en probeer het daarna opnieuw. '
      'Plan je examen pas na $readyExams proefexamens met $readyMark of meer.';
}

class ExamResultScreen extends StatelessWidget {
  const ExamResultScreen({super.key, required this.draft, required this.outcome});
  final ExamDraft draft;
  final ExamOutcome outcome;

  void _practise(BuildContext context, Unit unit) {
    final questions = AppScope.read(context).unitRound(unit);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => LessonScreen(title: unit.title, questions: questions),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final wrong = draft.questions.where((q) => !outcome.correctById[q.id]!).toList();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              // Lazy: up to fifty questions with drawings follow the summary.
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                itemCount: wrong.length + 1,
                itemBuilder: (context, i) =>
                    Centered(child: i == 0 ? _summary(context, app, wrong.length) : _wrong(context, app, wrong[i - 1])),
              ),
            ),
            BottomBar(child: RoadButton('Klaar', onPressed: () => Navigator.of(context).pop())),
          ],
        ),
      ),
    );
  }

  Widget _summary(BuildContext context, AppState app, int wrong) {
    final c = RoadColors.of(context);
    final text = Theme.of(context).textTheme;
    final result = outcome.result;
    final reward = outcome.reward;
    final units = [
      for (final u in app.content.units)
        if (result.perUnit[u.id] case final score?) (unit: u, score: score),
    ];
    final weakest = [...units.where((u) => u.score.$1 < u.score.$2)]
      ..sort((a, b) => (a.score.$1 / a.score.$2).compareTo(b.score.$1 / b.score.$2));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Verdict(passed: result.passed),
        const SizedBox(height: 16),
        Text('${result.correct} van de ${result.total} goed', textAlign: TextAlign.center, style: text.headlineMedium),
        const SizedBox(height: 10),
        _ScoreRoad(result.correct, result.total),
        const SizedBox(height: 12),
        if (reward == null)
          Text(
            'Je hebt niets ingevuld, dus dit examen telt niet mee.',
            textAlign: TextAlign.center,
            style: text.bodyLarge,
          )
        else ...[
          if (result.fresh > 0)
            Text(
              result.fresh == 1
                  ? '1 van de ${result.total} was nieuw voor je'
                  : '${result.fresh} van de ${result.total} waren nieuw voor je',
              textAlign: TextAlign.center,
              style: text.bodyLarge,
            ),
          const SizedBox(height: 14),
          _RewardRow(reward),
          const SizedBox(height: 14),
          RoadCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.signpost, color: c.selectedMark),
                const SizedBox(width: 12),
                Expanded(child: Text(examAdvice(app.progress.exams), style: text.bodyLarge)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 26),
        Semantics(header: true, child: Text('Per onderwerp', style: text.titleLarge)),
        const SizedBox(height: 10),
        for (final u in units) _TopicScore(u.unit.title, u.score.$1, u.score.$2),
        if (weakest.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Hier valt het meeste te winnen:', style: TextStyle(color: c.muted)),
          const SizedBox(height: 6),
          RoadButton(
            'Oefen ${weakest.first.unit.title}',
            tone: ButtonTone.yellow,
            onPressed: () => _practise(context, weakest.first.unit),
          ),
        ],
        if (wrong > 0) ...[
          const SizedBox(height: 28),
          Semantics(header: true, child: Text('Foute antwoorden', style: text.titleLarge)),
          Text('Wat je fout beantwoordde, staat ook klaar bij Oefenen.', style: TextStyle(color: c.muted)),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _wrong(BuildContext context, AppState app, Question q) {
    final answered = draft.answers.containsKey(q.id);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: RoadCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!answered)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'Niet beantwoord',
                  style: TextStyle(color: RoadColors.of(context).warnText, fontWeight: FontWeight.w800),
                ),
              ),
            QuestionView(
              question: q,
              random: Random(q.id.hashCode),
              signs: app.content.signs,
              initialAnswer: draft.answers[q.id],
              revealed: true,
              onAnswer: (_) {},
            ),
            const SizedBox(height: 12),
            if (q is NumberQuestion)
              Text('Juiste antwoord: ${correctAnswerText(q)}', style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(q.explanation, style: text.bodyMedium),
            if (q.source case final source?)
              Text(source, style: TextStyle(color: RoadColors.of(context).muted, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

/// The verdict on a signpost that is planted at the roadside.
class _Verdict extends StatelessWidget {
  const _Verdict({required this.passed});
  final bool passed;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final (board, ink) = passed ? (c.signBlue, Colors.white) : (c.yellow, RoadColors.onYellow);
    final sign = Column(
      children: [
        SignBoard(
          color: board,
          line: ink,
          child: SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                passed ? 'GESLAAGD' : 'Nog niet geslaagd',
                style: TextStyle(
                  color: ink,
                  fontSize: passed ? 48 : 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: passed ? 3 : 0,
                  height: 1.2,
                ),
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [for (var i = 0; i < 2; i++) Container(width: 9, height: 26, color: c.control)],
        ),
        Container(
          height: 6,
          decoration: BoxDecoration(color: c.asphalt, borderRadius: BorderRadius.circular(3)),
        ),
      ],
    );
    return Semantics(
      container: true,
      header: true,
      liveRegion: true,
      excludeSemantics: true,
      label: passed ? 'Geslaagd!' : 'Nog niet geslaagd',
      child: ClipRect(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? 0 : 1, end: 0),
          duration: const Duration(milliseconds: 900),
          curve: passed ? Curves.bounceOut : Curves.easeOut,
          builder: (_, v, child) => FractionalTranslation(translation: Offset(0, -v), child: child),
          child: sign,
        ),
      ),
    );
  }
}

/// Score as distance driven, with a stop line at the pass mark.
class _ScoreRoad extends StatelessWidget {
  const _ScoreRoad(this.correct, this.total);
  final int correct, total;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final mark = examPassMark / total;
    return Semantics(
      excludeSemantics: true,
      label: '$examPassMark goed is genoeg om te slagen',
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                RoadProgress(correct / total, color: correct >= examPassMark ? c.good : c.yellow),
                Positioned(
                  left: box.maxWidth * mark - 2,
                  top: -5,
                  bottom: -5,
                  child: Container(width: 4, color: c.ink),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment(2 * mark - 1, 0),
              child: Text(
                '$examPassMark = geslaagd',
                style: TextStyle(color: c.muted, fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RewardRow extends StatelessWidget {
  const _RewardRow(this.reward);
  final Reward reward;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    Widget item(IconData icon, Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 6),
        Flexible(child: Text(label, style: Theme.of(context).textTheme.titleMedium)),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 20,
      runSpacing: 8,
      children: [
        item(Icons.add_road, c.selectedMark, '+${reward.km} km'),
        item(Icons.local_fire_department, RoadColors.flame, '${dagen(reward.streak)} op rij'),
        if (reward.goalReached) item(Icons.flag, c.goodMark, 'Dagdoel gehaald'),
        if (reward.freezeEarned) item(Icons.build_circle, c.selectedMark, 'Pechhulp verdiend'),
      ],
    );
  }
}

class _TopicScore extends StatelessWidget {
  const _TopicScore(this.title, this.correct, this.total);
  final String title;
  final int correct, total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      container: true,
      excludeSemantics: true,
      label: '$title: $correct van $total goed',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: Theme.of(context).textTheme.bodyMedium)),
              const SizedBox(width: 10),
              Text('$correct/$total', style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 4),
          RoadProgress(correct / total, height: 10, color: RoadColors.of(context).good),
        ],
      ),
    ),
  );
}
