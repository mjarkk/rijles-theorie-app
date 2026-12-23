import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../scene/scene_view.dart';
import '../state/app_state.dart';
import '../state/exam_draft.dart';
import '../state/progress.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/question_view.dart';
import 'exam_result.dart';
import 'lesson.dart';

class ExamIntroScreen extends StatelessWidget {
  const ExamIntroScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final c = RoadColors.of(context);
    final exams = app.progress.exams;
    final open = app.openDraft;
    final minutes = (app.progress.extraTime ? examDurationExtra : examDuration).inMinutes;
    // The exam is made before the push: a route builder runs again whenever the
    // app state changes, which would swap the questions halfway.
    void show(ExamDraft draft) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => ExamScreen(draft: draft)));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Centered(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: LargeText(child: Text('Proefexamen', style: text.headlineMedium)),
            ),
            const SizedBox(height: 10),
            Text(
              'Net als bij het CBR: $examQuestions vragen in $minutes minuten. '
              'Met $examPassMark goed ben je geslaagd. Je ziet pas aan het einde wat goed en fout was.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 18),
            if (open != null) ...[
              RoadCard(
                borderColor: c.yellow,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Je hebt nog een examen openstaan', style: text.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      open.deadline.isAfter(app.now())
                          ? '${open.answers.length} van ${open.questions.length} beantwoord. De tijd loopt door.'
                          : 'De tijd is om. Bekijk je uitslag.',
                      style: TextStyle(color: c.muted),
                    ),
                    const SizedBox(height: 12),
                    RoadButton('Verder met dit examen', tone: ButtonTone.yellow, onPressed: () => show(open)),
                    const SizedBox(height: 8),
                    RoadButton('Weggooien', tone: ButtonTone.danger, onPressed: () => _discard(context, app)),
                  ],
                ),
              ),
            ] else ...[
              RoadButton('Start proefexamen', tone: ButtonTone.yellow, onPressed: () => show(app.startExam())),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Extra tijd (45 minuten)'),
                subtitle: const Text('Zoals het CBR-examen met extra tijd, bijvoorbeeld bij dyslexie.'),
                value: app.progress.extraTime,
                onChanged: (v) => app.updateSettings((p) => p.extraTime = v),
              ),
            ],
            const SizedBox(height: 28),
            Semantics(header: true, child: Text('Eerdere examens', style: text.titleLarge)),
            const SizedBox(height: 10),
            if (exams.isEmpty) Text('Je hebt nog geen proefexamen gedaan.', style: TextStyle(color: c.muted)),
            for (final e in exams.reversed.take(20))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: RoadCard(
                  child: Row(
                    children: [
                      Icon(e.passed ? Icons.check_circle : Icons.cancel, color: e.passed ? c.goodMark : c.badMark),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Wrap(
                          spacing: 14,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(e.passed ? 'Geslaagd' : 'Gezakt', style: text.titleMedium),
                            Text('${e.correct}/${e.total}', style: text.titleMedium),
                            Text(e.day.split('-').reversed.join('-'), style: TextStyle(color: c.muted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _discard(BuildContext context, AppState app) async {
  final sure = await confirmLeave(
    context,
    'Je antwoorden verdwijnen en je krijgt geen uitslag.',
    title: 'Examen weggooien?',
    leave: 'Weggooien',
    stay: 'Bewaren',
    danger: true,
  );
  if (sure) app.discardDraft();
}

class ExamScreen extends StatefulWidget {
  const ExamScreen({super.key, required this.draft});
  final ExamDraft draft;

  @override
  State<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends State<ExamScreen> {
  late final ExamDraft _draft = widget.draft;
  late final Timer _timer;
  final _partialOrders = <String, List<String>>{};
  var _finished = false;

  AppState get _app => AppScope.read(context);

  Duration get _left {
    final left = _draft.deadline.difference(_app.now());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _left == Duration.zero ? _finish() : setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final q in _draft.questions) {
      precacheScene(context, q.scene);
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _timer.cancel();
    final outcome = _app.finishExam(_draft);
    final own = ModalRoute.of(context);
    Navigator.of(context)
      ..popUntil((r) => r == own)
      ..pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ExamResultScreen(draft: _draft, outcome: outcome),
        ),
      );
  }

  Future<void> _tryFinish() async {
    final open = _draft.questions.length - _draft.answers.length;
    if (open > 0) {
      final hand = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Examen inleveren?'),
          content: Text('Je hebt $open ${open == 1 ? 'vraag' : 'vragen'} nog niet beantwoord. Die tellen als fout.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Inleveren')),
            FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text('Naar de open vraag')),
          ],
        ),
      );
      if (!mounted || _finished) return;
      if (hand != true) {
        if (hand == false) _go(_draft.firstOpen);
        return;
      }
    }
    _finish();
  }

  void _go(int index) {
    setState(() => _draft.index = index);
    _app.saveDraft(_draft);
  }

  void _answer(String id, Object? answer) {
    setState(() => answer == null ? _draft.answers.remove(id) : _draft.answers[id] = answer);
    _app.saveDraft(_draft);
  }

  Future<void> _overview() async {
    final index = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExamOverview(draft: _draft),
    );
    if (index != null && mounted && !_finished) _go(index);
  }

  Future<void> _leave() async {
    final stop = await confirmLeave(context, 'Je kunt dit examen later afmaken, maar de tijd loopt door.');
    if (!stop || !mounted || _finished) return;
    _finished = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final index = _draft.index;
    final q = _draft.questions[index];
    final c = RoadColors.of(context);
    final left = _left;
    final last = index == _draft.questions.length - 1;
    final flagged = _draft.flagged.contains(q.id);
    final hurry = left.inMinutes < 5;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_finished) _leave();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Centered(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 12, 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(Icons.close),
                        tooltip: 'Stoppen',
                      ),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: _overview,
                          style: TextButton.styleFrom(foregroundColor: c.ink, alignment: Alignment.centerLeft),
                          icon: const Icon(Icons.grid_view_rounded, size: 20),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${index + 1} van ${_draft.questions.length}',
                              semanticsLabel: 'Vraag ${index + 1} van ${_draft.questions.length}, open overzicht',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          setState(() => flagged ? _draft.flagged.remove(q.id) : _draft.flagged.add(q.id));
                          _app.saveDraft(_draft);
                        },
                        isSelected: flagged,
                        icon: const Icon(Icons.flag_outlined),
                        selectedIcon: Icon(Icons.flag, color: c.badText),
                        tooltip: flagged ? 'Markering weghalen' : 'Vraag markeren',
                      ),
                      const SizedBox(width: 4),
                      Semantics(
                        label: 'Nog ${left.inMinutes} minuten',
                        excludeSemantics: true,
                        child: Text(
                          '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: hurry ? c.badText : c.ink,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Centered(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 6),
                  child: RoadProgress(_draft.answers.length / _draft.questions.length, height: 10),
                ),
              ),
              Expanded(
                child: QuestionView(
                  key: ValueKey(q.id),
                  question: q,
                  // Seeded, so options keep their order when paging back.
                  random: Random(q.id.hashCode),
                  signs: _app.content.signs,
                  initialAnswer: _draft.answers[q.id],
                  initialPartialOrder: _partialOrders[q.id],
                  onPartialOrder: (items) => _partialOrders[q.id] = items,
                  onAnswer: (a) => _answer(q.id, a),
                  onSubmit: last ? null : () => _go(index + 1),
                  action: Row(
                    children: [
                      Expanded(
                        child: RoadButton(
                          'Vorige',
                          tone: ButtonTone.plain,
                          onPressed: index == 0 ? null : () => _go(index - 1),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: last
                            ? RoadButton('Inleveren', tone: ButtonTone.yellow, onPressed: _tryFinish)
                            : RoadButton('Volgende', onPressed: () => _go(index + 1)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExamOverview extends StatelessWidget {
  const _ExamOverview({required this.draft});
  final ExamDraft draft;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final open = draft.questions.length - draft.answers.length;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text('Overzicht', style: Theme.of(context).textTheme.titleLarge)),
            Text(
              open == 0 ? 'Alles is beantwoord.' : 'Nog $open open. Een vlag betekent: gemarkeerd.',
              style: TextStyle(color: c.muted),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, q) in draft.questions.indexed)
                  _cell(context, i, answered: draft.answers.containsKey(q.id), flagged: draft.flagged.contains(q.id)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, int i, {required bool answered, required bool flagged}) {
    final c = RoadColors.of(context);
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: 'Vraag ${i + 1}, ${answered ? 'beantwoord' : 'open'}${flagged ? ', gemarkeerd' : ''}',
      onTap: () => Navigator.pop(context, i),
      child: FocusRing(
        radius: 10,
        child: Material(
          color: answered ? c.signBlue : c.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: i == draft.index ? c.ink : (answered ? c.signBlue : c.muted), width: 2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.pop(context, i),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${i + 1}',
                      style: TextStyle(fontWeight: FontWeight.w800, color: answered ? Colors.white : c.ink),
                    ),
                    if (flagged) Icon(Icons.flag, size: 14, color: answered ? Colors.white : c.badText),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
