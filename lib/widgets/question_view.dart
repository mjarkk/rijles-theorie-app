import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../data/content.dart';
import '../models/question.dart';
import '../scene/scene_view.dart';
import '../state/session.dart';
import '../theme.dart';
import 'common.dart';
import 'glide.dart';
import 'match_board.dart';
import 'option_tile.dart';

/// Shows one question. Reports every change of the answer, with null while it
/// is incomplete. Give it a key per attempt so its shuffled order is redone.
///
/// With [action] it fills the space it gets and scrolls by itself, with the
/// picture next to the answers on a low, wide screen. Without, it is a plain
/// column for use in a list.
class QuestionView extends StatefulWidget {
  const QuestionView({
    super.key,
    required this.question,
    required this.onAnswer,
    required this.random,
    this.signs = const {},
    this.initialAnswer,
    this.initialPartialOrder,
    this.onPartialOrder,
    this.revealed = false,
    this.onSubmit,
    this.leading,
    this.action,
    this.feedback,
    this.feedbackColor,
  });

  final Question question;
  final ValueChanged<Object?> onAnswer;
  final Random random;

  /// For describing signs to screen readers.
  final Map<String, SignInfo> signs;
  final Object? initialAnswer;

  /// An unfinished order, which is no answer yet but should survive paging.
  final List<String>? initialPartialOrder;
  final ValueChanged<List<String>>? onPartialOrder;

  /// Marks right and wrong and stops further input.
  final bool revealed;

  /// Enter on the number field.
  final VoidCallback? onSubmit;

  /// Above the question.
  final Widget? leading;

  /// Buttons that stay in view.
  final Widget? action;
  final Widget? feedback;
  final Color? feedbackColor;

  @override
  State<QuestionView> createState() => _QuestionViewState();
}

/// Phones on their side: too low to stack a picture, answers and feedback.
bool isLowAndWide(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return size.width > size.height && size.height < 520;
}

class _QuestionViewState extends State<QuestionView> {
  late Object? _answer = widget.initialAnswer;
  late List<String> _partialOrder = widget.initialPartialOrder ?? const [];
  late final List<int> _order = _optionOrder();
  late final List<String> _shuffledItems = _shuffleItems();
  late final _number = TextEditingController(
    text: switch (widget.initialAnswer) {
      final num n => formatNumber(n),
      _ => '',
    },
  );
  final _scroll = ScrollController();
  final _promptFocus = FocusNode(skipTraversal: true);
  final _numberFocus = FocusNode();
  final _promptKey = GlobalKey();
  final _boardKey = GlobalKey();
  final _tileKeys = <Object, GlobalKey>{};
  final _missedPairs = <MatchPair>{};

  Question get q => widget.question;

  GlobalKey _tileKey(Object id) => _tileKeys[id] ??= GlobalKey();

  static num? _leadingNumber(String option) {
    final match = RegExp(r'^\d[\d.]*(,\d+)?').stringMatch(option);
    return match == null ? null : num.tryParse(match.replaceAll('.', '').replaceAll(',', '.'));
  }

  List<int> _optionOrder() {
    final options = switch (q) {
      ChoiceQuestion(:final options) || MultiQuestion(:final options) => options,
      _ => const <String>[],
    };
    final order = [for (var i = 0; i < options.length; i++) i];
    final numbers = [for (final o in options) _leadingNumber(o)];
    if (numbers.isNotEmpty && !numbers.contains(null)) {
      return order..sort((a, b) => numbers[a]!.compareTo(numbers[b]!));
    }
    return order..shuffle(widget.random);
  }

  List<String> _shuffleItems() {
    final question = q;
    if (question is! OrderQuestion) return const [];
    final items = [...question.items]..shuffle(widget.random);
    // A shuffle that lands on the solution would give the answer away.
    return items.join('\n') == question.items.join('\n') ? items.reversed.toList() : items;
  }

  void _set(Object? answer) {
    if (widget.revealed) return;
    HapticFeedback.selectionClick();
    setState(() => _answer = answer);
    widget.onAnswer(answer);
  }

  VoidCallback? _tap(VoidCallback action) => widget.revealed ? null : action;

  @override
  void initState() {
    super.initState();
    if (widget.action != null && !widget.revealed) WidgetsBinding.instance.addPostFrameCallback((_) => _focusStart());
  }

  @override
  void didUpdateWidget(QuestionView old) {
    super.didUpdateWidget(old);
    if (widget.revealed && !old.revealed) WidgetsBinding.instance.addPostFrameCallback((_) => _showResult());
  }

  @override
  void dispose() {
    _number.dispose();
    _scroll.dispose();
    _promptFocus.dispose();
    _numberFocus.dispose();
    super.dispose();
  }

  /// Starts a new question at its text, or in the number field when the
  /// keyboard leaves enough of the question in view.
  void _focusStart() {
    if (!mounted) return;
    final softKeyboard = defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;
    if (q is NumberQuestion &&
        !MediaQuery.accessibleNavigationOf(context) &&
        (!softKeyboard || MediaQuery.sizeOf(context).height >= 700)) {
      _numberFocus.requestFocus();
      return;
    }
    _promptFocus.requestFocus();
    _promptKey.currentContext?.findRenderObject()?.sendSemanticsEvent(const FocusSemanticEvent());
  }

  /// Brings the right answer and the learner's own above the feedback, as far
  /// as they fit together.
  void _showResult() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final still = MediaQuery.disableAnimationsOf(context);
    double? top, bottom;
    if (isLowAndWide(context) && _hasPicture) {
      (top, bottom) = (0, 0);
    } else {
      for (final id in _resultTiles()) {
        final box = _tileKeys[id]?.currentContext?.findRenderObject();
        if (box is! RenderBox) continue;
        final start = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
        final t = min(top ?? start, start), b = max(bottom ?? 0, start + box.size.height);
        if (top != null && b - t > position.viewportDimension - 24) break;
        (top, bottom) = (t, b);
      }
    }
    if (top == null || bottom == null) return;
    const margin = 12;
    final highest = top - margin;
    final lowest = min(highest, bottom + margin - position.viewportDimension);
    final target = position.pixels.clamp(lowest, highest).clamp(0.0, position.maxScrollExtent);
    if (target == position.pixels) return;
    still
        ? _scroll.jumpTo(target)
        : _scroll.animateTo(target, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
  }

  bool get _hasPicture => q.scene != null || q.signs.isNotEmpty;

  /// Most important first.
  Iterable<Object> _resultTiles() => switch (q) {
    ChoiceQuestion(:final answer) => [answer, ?_answer],
    YesNoQuestion(:final answer) => [answer, ?_answer],
    HotspotQuestion(:final answer) => [answer, ?_answer],
    MultiQuestion(:final answers) => _order.where((i) => answers.contains(i) || _chosen.contains(i)),
    OrderQuestion(:final items) => items,
    NumberQuestion() => const ['getal'],
    MatchQuestion(:final pairs) => {..._missedPairs, ...pairs},
  };

  @override
  Widget build(BuildContext context) {
    final action = widget.action;
    if (action == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_stem(context), _answers(context)]);
    }
    final feedback = widget.feedback;
    if (isLowAndWide(context)) return _sideBySide(context, action, feedback);
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: Centered(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [?widget.leading, _stem(context), _answers(context)],
              ),
            ),
          ),
        ),
        _SlideUp(
          key: ValueKey(feedback != null),
          active: feedback != null,
          child: BottomBar(
            color: widget.feedbackColor,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (feedback != null) ...[feedback, const SizedBox(height: 10)],
                action,
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The feedback goes where there is room: under a bare question, or next to
  /// the picture.
  Widget _sideBySide(BuildContext context, Widget action, Widget? feedback) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1000),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?widget.leading,
                  _stem(context),
                  if (feedback != null && !_hasPicture) _feedbackCard(feedback),
                ],
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(10, 8, 18, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (feedback != null && _hasPicture) ...[_feedbackCard(feedback), const SizedBox(height: 16)],
                        _answers(context),
                      ],
                    ),
                  ),
                ),
                Padding(padding: const EdgeInsets.fromLTRB(10, 6, 18, 10), child: action),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _feedbackCard(Widget feedback) =>
      RoadCard(color: widget.feedbackColor, padding: const EdgeInsets.all(12), child: feedback);

  Widget _stem(BuildContext context) {
    final question = q;
    // Leaves room for two answers on a phone, also under a long question.
    final share = isLowAndWide(context) ? 0.6 : (question.prompt.length > 110 ? 0.3 : 0.38);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          key: _promptKey,
          container: true,
          header: true,
          child: Focus(
            focusNode: _promptFocus,
            child: LargeText(child: Text(question.prompt, style: Theme.of(context).textTheme.titleLarge)),
          ),
        ),
        const SizedBox(height: 14),
        if (question.signs.isNotEmpty) ...[
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 14,
            runSpacing: 12,
            children: [
              for (final s in question.signs)
                SignPlate(
                  child: SignImage(s, size: question.signs.length > 2 ? 72 : 104, label: _look(s)),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (question.scene case final scene?) ...[
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 400, maxHeight: MediaQuery.sizeOf(context).height * share),
              child: SceneView(
                scene: scene,
                signLabel: widget.signs.lookOf,
                onActorTap: question is HotspotQuestion && !widget.revealed ? _set : null,
                selectedActor: question is HotspotQuestion && !widget.revealed ? _answer as String? : null,
                correctActor: question is HotspotQuestion && widget.revealed ? question.answer : null,
                wrongActor: question is HotspotQuestion && widget.revealed && _answer != question.answer
                    ? _answer as String?
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
      ],
    );
  }

  String? _look(String code) => switch (widget.signs[code]?.look) {
    final String look when look.isNotEmpty => look,
    _ => null,
  };

  Widget _answers(BuildContext context) => switch (q) {
    final ChoiceQuestion question when question.optionSigns => _signGrid(question),
    final ChoiceQuestion question => _tiles([
      for (final i in _order)
        OptionTile(
          key: _tileKey(i),
          text: question.options[i],
          chosen: _answer == i,
          state: _optionState(selected: _answer == i, right: question.answer == i),
          onTap: _tap(() => _set(i)),
        ),
    ]),
    final YesNoQuestion question => _tiles([
      for (final v in [true, false])
        OptionTile(
          key: _tileKey(v),
          text: v ? 'Ja' : 'Nee',
          chosen: _answer == v,
          state: _optionState(selected: _answer == v, right: question.answer == v),
          onTap: _tap(() => _set(v)),
        ),
    ]),
    final MultiQuestion question => _multi(question),
    final NumberQuestion question => _numberField(question),
    final OrderQuestion question => _ordering(question),
    final HotspotQuestion question => _tiles(
      hint: widget.revealed ? null : 'Tik in de tekening of kies hier',
      compact: true,
      [
        for (final actor in question.scene!.actors)
          OptionTile(
            key: _tileKey(actor.id),
            compact: true,
            text: '${actorName(actor.id)} (${actor.kind.name})',
            chosen: _answer == actor.id,
            state: _optionState(selected: _answer == actor.id, right: question.answer == actor.id),
            onTap: _tap(() => _set(actor.id)),
          ),
      ],
    ),
    final MatchQuestion question => MatchBoard(
      key: _boardKey,
      question: question,
      random: widget.random,
      signs: widget.signs,
      revealed: widget.revealed,
      rowKey: _tileKey,
      onMiss: _missedPairs.add,
      onDone: _set,
    ),
  };

  Widget _tiles(List<Widget> tiles, {String? hint, bool compact = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (hint != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            hint,
            style: TextStyle(color: RoadColors.of(context).muted, fontWeight: FontWeight.w600),
          ),
        ),
      if (compact)
        Wrap(spacing: 8, runSpacing: 12, children: tiles)
      else
        for (final (i, tile) in tiles.indexed) ...[if (i > 0) const SizedBox(height: 10), tile],
    ],
  );

  OptionState _optionState({required bool selected, required bool right}) {
    if (!widget.revealed) return selected ? OptionState.selected : OptionState.idle;
    if (right) return OptionState.right;
    return selected ? OptionState.wrong : OptionState.idle;
  }

  Widget _signGrid(ChoiceQuestion question) => LayoutBuilder(
    builder: (context, box) => Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final (n, i) in _order.indexed)
          SizedBox(
            width: (box.maxWidth - 12) / 2,
            child: OptionTile(
              key: _tileKey(i),
              plate: true,
              chosen: _answer == i,
              state: _optionState(selected: _answer == i, right: question.answer == i),
              onTap: _tap(() => _set(i)),
              semantics: ['Bord ${n + 1}', ?_look(question.options[i])].join(': '),
              child: Center(
                child: ExcludeSemantics(child: SignImage(question.options[i], size: min(104, box.maxWidth / 3.4))),
              ),
            ),
          ),
      ],
    ),
  );

  Set<int> get _chosen => (_answer as Set<int>?) ?? const {};

  Widget _multi(MultiQuestion question) => _tiles(hint: 'Meerdere antwoorden mogelijk', [
    for (final i in _order)
      () {
        final chosen = _chosen.contains(i);
        final missed = widget.revealed && !chosen && question.answers.contains(i);
        return OptionTile(
          key: _tileKey(i),
          text: question.options[i],
          kind: OptionKind.checkbox,
          chosen: chosen,
          tag: missed ? 'Gemist' : null,
          state: missed ? OptionState.missed : _optionState(selected: chosen, right: question.answers.contains(i)),
          onTap: _tap(() {
            final next = {..._chosen};
            if (!next.remove(i)) next.add(i);
            _set(next.isEmpty ? null : next);
          }),
        );
      }(),
  ]);

  Widget _numberField(NumberQuestion question) {
    final c = RoadColors.of(context);
    final ok = widget.revealed ? isCorrect(question, _answer) : null;
    final (fill, line, width) = switch (ok) {
      null => (c.card, c.control, 2.0),
      true => (c.goodSoft, c.goodMark, 3.0),
      false => (c.badSoft, c.badMark, 3.0),
    };
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );
    final label = question.unit.isEmpty ? 'Jouw antwoord' : 'Jouw antwoord in ${question.unit}';
    final unit = ExcludeSemantics(
      child: Text(question.unit, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
    );
    final unitBeside = question.unit.isNotEmpty && question.unit.length <= 8;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          Row(
            key: _tileKey('getal'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: TextField(
                    controller: _number,
                    focusNode: _numberFocus,
                    readOnly: widget.revealed,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'))],
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: c.ink),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: fill,
                      label: Text('Antwoord', semanticsLabel: label),
                      floatingLabelBehavior: FloatingLabelBehavior.always,
                      floatingLabelAlignment: FloatingLabelAlignment.center,
                      labelStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: c.muted),
                      enabledBorder: border(line, width),
                      focusedBorder: border(ok == null ? c.selectedMark : line, 3),
                    ),
                    onChanged: (text) {
                      _answer = parseNumber(text);
                      widget.onAnswer(_answer);
                    },
                    onSubmitted: (_) => widget.onSubmit?.call(),
                  ),
                ),
              ),
              if (unitBeside) ...[const SizedBox(width: 12), unit],
              const SizedBox(width: 10),
              SizedBox(
                width: 24,
                child: ok == null
                    ? null
                    : Icon(ok ? Icons.check_circle : Icons.cancel, color: line, semanticLabel: ok ? 'goed' : 'fout'),
              ),
            ],
          ),
          if (question.unit.isNotEmpty && !unitBeside) Padding(padding: const EdgeInsets.only(top: 8), child: unit),
        ],
      ),
    );
  }

  Widget _ordering(OrderQuestion question) {
    final chosen = _answer as List<String>? ?? _partialOrder;
    // Vehicles from the drawing are short names, so they fit next to each other
    // and the drawing stays in view.
    final compact = question.scene != null && question.items.every((i) => i.length <= 20);
    final tiles = [
      for (final item in widget.revealed ? question.items : _shuffledItems)
        Glide(
          key: ValueKey(item),
          child: KeyedSubtree(
            key: _tileKey(item),
            child: _orderTile(question, item, chosen.indexOf(item), compact: compact),
          ),
        ),
    ];
    return GlideArea(
      child: _tiles(
        tiles,
        hint: widget.revealed ? 'Dit is de juiste volgorde' : 'Tik ze aan in de juiste volgorde',
        compact: compact,
      ),
    );
  }

  Widget _orderTile(OrderQuestion question, String item, int place, {required bool compact}) {
    final rightPlace = question.items.indexOf(item);
    final ok = place == rightPlace;
    return OptionTile(
      kind: OptionKind.order,
      compact: compact,
      text: item,
      badge: widget.revealed ? '${rightPlace + 1}' : (place < 0 ? '' : '${place + 1}'),
      tag: widget.revealed && !ok && place >= 0 ? 'jij: ${place + 1}' : null,
      state: widget.revealed
          ? (ok ? OptionState.right : (place < 0 ? OptionState.idle : OptionState.wrong))
          : (place < 0 ? OptionState.idle : OptionState.selected),
      onTap: _tap(() {
        final next = [...(_answer as List<String>? ?? _partialOrder)];
        if (!next.remove(item)) next.add(item);
        _partialOrder = next;
        widget.onPartialOrder?.call(next);
        _set(next.length == question.items.length ? next : null);
      }),
    );
  }
}

class _SlideUp extends StatelessWidget {
  const _SlideUp({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!active || MediaQuery.disableAnimationsOf(context)) return child;
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) => FractionalTranslation(translation: Offset(0, v), child: child),
        child: child,
      ),
    );
  }
}

/// Bar under a scrolling page.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.child, this.color});
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color,
      border: Border(top: BorderSide(color: RoadColors.of(context).line, width: 2)),
    ),
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
    child: Align(
      heightFactor: 1,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: child),
    ),
  );
}
