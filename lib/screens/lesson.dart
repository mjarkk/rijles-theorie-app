import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/course.dart';
import '../models/question.dart';
import '../scene/scene_view.dart';
import '../state/app_state.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/feedback.dart';
import '../widgets/question_view.dart';
import '../widgets/tips.dart';
import 'finish.dart';

/// Runs tips and questions for a lesson or, without [lesson], a practice round.
class LessonScreen extends StatefulWidget {
  const LessonScreen({super.key, required this.title, required this.questions, this.tips = const [], this.lesson});
  final String title;
  final List<Tip> tips;
  final List<Question> questions;
  final Lesson? lesson;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  late final _session = AppScope.read(context).startSession(widget.questions);
  final _scroll = ScrollController();

  // Kept apart from the session: this screen is still rebuilt while it slides
  // away, when the queue is already empty.
  late Question _question = _session.current;
  late bool _isRetry = _session.isRetry;
  var _finished = false;
  var _tip = 0;
  var _attempt = 0;
  Object? _answer;
  bool? _result;
  Timer? _tapGuard;

  bool get _inTips => _tip < widget.tips.length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final q in widget.questions) {
      precacheScene(context, q.scene);
    }
  }

  @override
  void dispose() {
    _tapGuard?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _check() {
    if (_answer == null || _result != null) return;
    final ok = isCorrect(_question, _answer);
    ok ? HapticFeedback.lightImpact() : HapticFeedback.heavyImpact();
    FocusManager.instance.primaryFocus?.unfocus();
    _tapGuard = Timer(const Duration(milliseconds: 400), () {});
    setState(() => _result = ok);
  }

  void _next() {
    // "Verder" appears where "Controleer" was; without this pause a double tap
    // skips the explanation.
    if (_finished || (_tapGuard?.isActive ?? false)) return;
    AppScope.read(context).answer(_session, correct: _result!);
    if (_session.done) {
      _finished = true;
      final reward = AppScope.read(context).finishSession(_session, lesson: widget.lesson);
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => FinishScreen(
            title: widget.title,
            isLesson: widget.lesson != null,
            reward: reward,
            correct: _session.firstTryCorrect,
            total: _session.total,
          ),
        ),
      );
      return;
    }
    setState(() {
      _question = _session.current;
      _isRetry = _session.isRetry;
      _answer = null;
      _result = null;
      _attempt++;
    });
  }

  void _showTip(int tip) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() => _tip = tip);
  }

  void _answered(Object? answer) {
    setState(() => _answer = answer);
    // The last pair completes a matching question; there is nothing left to check.
    if (_question is MatchQuestion && answer != null) _check();
  }

  /// In a practice round: those of the lesson the question comes from.
  List<Tip> get _tipsHere {
    if (widget.tips.isNotEmpty) return widget.tips;
    final unit = AppScope.read(context).content.unitOf(_question.id);
    return unit?.lessons.where((l) => l.questions.contains(_question)).firstOrNull?.tips ?? const [];
  }

  Future<void> _close() async {
    final started = !_inTips && (_attempt > 0 || _answer != null);
    if (started && !await confirmLeave(context, 'Je antwoorden zijn bewaard, maar je maakt de ronde niet af.')) return;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _close();
    },
    child: Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Centered(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 18, 8),
                child: Row(
                  children: [
                    IconButton(onPressed: _close, icon: const Icon(Icons.close), tooltip: 'Stoppen'),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _inTips
                          ? Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            )
                          : RoadProgress(_session.fraction),
                    ),
                    if (_inTips && widget.tips.length > 1)
                      TextButton(onPressed: () => _showTip(widget.tips.length), child: const Text('Overslaan')),
                  ],
                ),
              ),
            ),
            Expanded(child: _inTips ? _tipPage() : _questionPage()),
          ],
        ),
      ),
    ),
  );

  Widget _tipPage() {
    final last = _tip == widget.tips.length - 1;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: Centered(
              child: TipCard(widget.tips[_tip], key: ValueKey(_tip), signs: AppScope.read(context).content.signs),
            ),
          ),
        ),
        BottomBar(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.tips.length > 1) ...[TipDots(_tip, widget.tips.length), const SizedBox(height: 12)],
              Row(
                children: [
                  if (_tip > 0) ...[
                    Expanded(
                      child: RoadButton('Vorige', tone: ButtonTone.plain, onPressed: () => _showTip(_tip - 1)),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 2,
                    child: RoadButton(last ? 'Start de vragen' : 'Verder', onPressed: () => _showTip(_tip + 1)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _questionPage() {
    final result = _result;
    final q = _question;
    final app = AppScope.read(context);
    final verdict = switch (result) {
      null => null,
      true => Verdict.good,
      false => q is MatchQuestion ? Verdict.almost : Verdict.bad,
    };
    final tips = _tipsHere;
    return QuestionView(
      key: ValueKey(_attempt),
      question: q,
      random: app.random,
      signs: app.content.signs,
      revealed: result != null,
      onAnswer: _answered,
      onSubmit: _check,
      leading: _isRetry ? const _RetryLabel() : null,
      feedbackColor: verdict == null ? null : AnswerFeedback.fill(context, verdict),
      feedback: verdict == null
          ? null
          : AnswerFeedback(
              verdict: verdict,
              title: switch (verdict) {
                Verdict.good => 'Goed!',
                Verdict.bad => 'Niet goed',
                Verdict.almost => 'Niet in één keer goed',
              },
              spokenAnswer: q is MatchQuestion
                  ? ''
                  : correctAnswerText(q, signName: (code) => app.content.signs[code]?.short ?? 'bord $code'),
              // Elsewhere the green tile shows it, but next to a picture on a low
              // screen the tiles are out of view.
              showAnswer:
                  verdict == Verdict.bad &&
                  (q is NumberQuestion ||
                      q is! HotspotQuestion && isLowAndWide(context) && (q.scene != null || q.signs.isNotEmpty)),
              explanation: q.explanation,
              source: q.source,
              onTips: tips.isEmpty ? null : () => showTips(context, tips, app.content.signs),
            ),
      action: switch (verdict) {
        null when q is MatchQuestion => const RoadButton('Zoek alle paren', onPressed: null),
        null => RoadButton('Controleer', onPressed: _answer == null ? null : _check),
        Verdict.good => RoadButton('Verder', autofocus: true, tone: ButtonTone.good, onPressed: _next),
        Verdict.bad => RoadButton('Verder', autofocus: true, tone: ButtonTone.bad, onPressed: _next),
        Verdict.almost => RoadButton('Verder', autofocus: true, tone: ButtonTone.yellow, onPressed: _next),
      },
    );
  }
}

class _RetryLabel extends StatelessWidget {
  const _RetryLabel();

  @override
  Widget build(BuildContext context) {
    final color = RoadColors.of(context).muted;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(Icons.replay, size: 18, color: color),
          const SizedBox(width: 6),
          Text(
            'Nog een keer proberen',
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirmLeave(
  BuildContext context,
  String message, {
  String title = 'Stoppen?',
  String leave = 'Stoppen',
  String stay = 'Doorgaan',
  bool danger = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            style: danger ? TextButton.styleFrom(foregroundColor: RoadColors.of(context).badText) : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(leave),
          ),
          FilledButton(onPressed: () => Navigator.pop(context, false), child: Text(stay)),
        ],
      ),
    ) ??
    false;
