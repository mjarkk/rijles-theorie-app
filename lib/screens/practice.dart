import 'package:flutter/material.dart';

import '../data/content.dart';
import '../models/course.dart';
import '../state/app_state.dart';
import '../state/progress.dart';
import '../state/streak.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/topic_bar.dart';
import 'rounds.dart';
import 'sign_catalog.dart';

class PracticeScreen extends StatelessWidget {
  const PracticeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    Widget heading(String title, String body) => Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: text.titleLarge)),
          const SizedBox(height: 4),
          Text(body, style: text.bodyMedium),
        ],
      ),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Centered(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text('Oefenen', style: text.headlineMedium)),
            const SizedBox(height: 14),
            const _ReviewCard(),
            heading('Per onderwerp', 'Tien vragen per ronde. De balk vult zich met vragen die je twee keer goed had.'),
            for (final unit in app.content.units) _TopicRow(unit),
            heading('Bordentrainer', 'Tien borden per ronde. De belangrijkste borden komen eerst.'),
            RoadButton(
              'Alle borden door elkaar',
              icon: Icons.shuffle,
              tone: ButtonTone.plain,
              onPressed: () => openRound(context, 'Bordentrainer', app.signRound()),
            ),
            const SizedBox(height: 10),
            RoadButton(
              'Alle borden bekijken',
              icon: Icons.menu_book,
              tone: ButtonTone.plain,
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SignCatalogScreen())),
            ),
            const SizedBox(height: 14),
            for (final category in app.content.signCategories) _SignRow(category),
          ],
        ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = RoadColors.of(context);
    final due = app.dueCount;
    final started = app.progress.cards.isNotEmpty;
    return RoadCard(
      borderColor: due > 0 ? c.selectedMark : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                due == 0 && started ? Icons.check_circle : Icons.replay,
                size: 30,
                color: due == 0 && started ? c.goodMark : c.selectedMark,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Slim herhalen',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(due > 0 ? _ready(due) : _nothingDue(app), style: TextStyle(color: c.muted, height: 1.35)),
                  ],
                ),
              ),
            ],
          ),
          if (due > 0) ...[
            const SizedBox(height: 14),
            RoadButton('Herhalen', onPressed: () => openRound(context, 'Slim herhalen', app.dueQuestions())),
          ],
        ],
      ),
    );
  }

  String _ready(int due) => due > reviewRound
      ? '$reviewRound van $due nu. De lastigste komen eerst.'
      : '$due ${due == 1 ? 'vraag staat' : 'vragen staan'} klaar.';

  String _nothingDue(AppState app) {
    final coming = [
      for (final e in app.progress.cards.entries)
        if (app.content.contains(e.key)) e.value.due,
    ]..sort();
    if (coming.isEmpty) return 'Vragen die je hebt gehad komen hier terug, vlak voordat je ze vergeet.';
    final days = daysBetween(app.today, coming.first);
    final n = coming.where((d) => d == coming.first).length;
    return 'Alles is herhaald. ${days == 1 ? 'Morgen' : 'Over $days dagen'} '
        '${n == 1 ? 'komt er 1 vraag' : 'komen er $n vragen'} terug.';
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow(this.unit);
  final Unit unit;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final mastery = app.mastery(unit);
    return _BarRow(
      bar: TopicBar(title: unit.title, count: '${(mastery * 100).round()}%', value: mastery),
      onTap: () => openRound(context, unit.title, app.unitRound(unit)),
    );
  }
}

class _SignRow extends StatelessWidget {
  const _SignRow(this.category);
  final String category;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final signs = app.content.trainerSigns.where((s) => s.category == category).toList();
    final known = signs
        .where((s) => (app.progress.cards['${Content.signPrefix}${s.code}']?.box ?? 0) >= knownBox)
        .length;
    return _BarRow(
      bar: TopicBar(title: category, count: '$known/${signs.length}', value: known / signs.length),
      sign: signs.first.code,
      onTap: () => openRound(context, category, app.signRound(category: category)),
    );
  }
}

class _BarRow extends StatelessWidget {
  const _BarRow({required this.bar, required this.onTap, this.sign});
  final TopicBar bar;
  final String? sign;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: RoadCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      onTap: onTap,
      child: Row(
        children: [
          if (sign != null && !TopicBar.stacked(context)) ...[
            SignPlate(
              padding: const EdgeInsets.all(4),
              radius: 10,
              child: ExcludeSemantics(child: SignImage(sign!, size: 40)),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(child: bar),
          Icon(Icons.chevron_right, color: RoadColors.of(context).muted),
        ],
      ),
    ),
  );
}
