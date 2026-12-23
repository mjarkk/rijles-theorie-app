import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/content.dart';
import '../models/question.dart';
import '../theme.dart';
import 'common.dart';
import 'glide.dart';
import 'option_tile.dart';

/// Two columns to pair up. A found pair comes together on one row; pairs that
/// first went wrong stay marked.
class MatchBoard extends StatefulWidget {
  const MatchBoard({
    super.key,
    required this.question,
    required this.random,
    required this.onDone,
    required this.signs,
    required this.rowKey,
    required this.onMiss,
    this.revealed = false,
  });
  final MatchQuestion question;
  final Random random;
  final Map<String, SignInfo> signs;
  final bool revealed;

  final Key Function(MatchPair) rowKey;
  final ValueChanged<MatchPair> onMiss;

  /// Called when all pairs are found, with whether that went without a miss.
  final ValueChanged<bool> onDone;

  @override
  State<MatchBoard> createState() => _MatchBoardState();
}

class _MatchBoardState extends State<MatchBoard> {
  late final _left = [...widget.question.pairs]..shuffle(widget.random);
  late var _right = [...widget.question.pairs]..shuffle(widget.random);
  late final _rightKeys = {for (final p in _right) p: GlobalKey()};
  MatchPair? _pickedLeft, _pickedRight;
  (MatchPair, MatchPair)? _miss;
  final _found = <MatchPair>{};
  final _missed = <MatchPair>{};
  var _message = 'Tik links en rechts wat bij elkaar hoort';

  @override
  void initState() {
    super.initState();
    if (widget.revealed) _joinAll();
  }

  @override
  void didUpdateWidget(MatchBoard old) {
    super.didUpdateWidget(old);
    if (widget.revealed && !old.revealed) _joinAll();
  }

  void _joinAll() {
    _miss = null;
    _found.addAll(_left);
    _right = [..._left];
    if (_missed.isNotEmpty) _message = 'Zo horen ze bij elkaar';
  }

  void _pick(MatchPair pair, {required bool left}) {
    setState(() {
      _miss = null;
      if (left) {
        _pickedLeft = _pickedLeft == pair ? null : pair;
      } else {
        _pickedRight = _pickedRight == pair ? null : pair;
      }
      final (l, r) = (_pickedLeft, _pickedRight);
      if (l == null || r == null) return;
      _pickedLeft = _pickedRight = null;
      if (l != r) {
        _miss = (l, r);
        _missed.add(l);
        widget.onMiss(l);
        _message = 'Die horen niet bij elkaar';
        HapticFeedback.heavyImpact();
        return;
      }
      _found.add(l);
      final row = _left.indexOf(l), from = _right.indexOf(l);
      _right[from] = _right[row];
      _right[row] = l;
      final open = _left.length - _found.length;
      _message = open == 0 ? 'Alle paren gevonden' : 'Goed, nog $open';
      HapticFeedback.lightImpact();
    });
    if (_found.length == _left.length) widget.onDone(_missed.isEmpty);
  }

  OptionState _state(MatchPair p, {required bool left}) {
    if (_found.contains(p)) return _missed.contains(p) ? OptionState.missed : OptionState.right;
    if ((left ? _miss?.$1 : _miss?.$2) == p) return OptionState.wrong;
    return (left ? _pickedLeft : _pickedRight) == p ? OptionState.selected : OptionState.idle;
  }

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    return GlideArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              _message,
              style: TextStyle(color: c.muted, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 10),
          for (final (i, l) in _left.indexed)
            Padding(
              key: widget.rowKey(l),
              padding: const EdgeInsets.only(bottom: 10),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: l.sign == null ? 1 : 2, child: _cell(l, left: true)),
                    SizedBox(
                      width: 10,
                      child: _found.contains(l)
                          ? Center(child: Container(height: 4, color: _missed.contains(l) ? c.warn : c.goodMark))
                          : null,
                    ),
                    Expanded(
                      flex: l.sign == null ? 1 : 3,
                      child: Glide(key: _rightKeys[_right[i]], child: _cell(_right[i], left: false)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cell(MatchPair p, {required bool left}) {
    final code = left ? p.sign : null;
    final look = widget.signs[code]?.look ?? '';
    return OptionTile(
      kind: OptionKind.pair,
      state: _state(p, left: left),
      onTap: widget.revealed || _found.contains(p) ? null : () => _pick(p, left: left),
      tag: left && widget.revealed && _missed.contains(p) ? 'Eerst fout' : null,
      plate: code != null,
      child: Center(
        child: code != null
            ? SignImage(code, size: 64, label: look.isEmpty ? null : look)
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  left ? p.left! : p.right,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: RoadColors.of(context).ink,
                  ),
                ),
              ),
      ),
    );
  }
}
