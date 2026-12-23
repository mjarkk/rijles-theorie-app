import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../state/plan.dart';
import '../state/progress.dart';
import '../state/streak.dart';
import '../theme.dart';
import 'common.dart';

/// Every lesson has ten questions.
const kmPerLesson = 10 * kmPerQuestion;

/// Goal in km -> name. Goals are whole lessons.
const dailyGoals = {20: 'Rustig', 40: 'Normaal', 60: 'Stevig', 100: 'Vol gas'};

DateTime dateOf(String dayKey) => DateTime.parse(dayKey);

String fullDate(BuildContext context, String dayKey) =>
    MaterialLocalizations.of(context).formatFullDate(dateOf(dayKey));

class DailyGoalPicker extends StatelessWidget {
  const DailyGoalPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(key: km, value: name) in dailyGoals.entries)
              ChoiceChip(
                label: Text('$name: ${km ~/ kmPerLesson} ${km == kmPerLesson ? 'les' : 'lessen'}'),
                selected: app.progress.dailyGoal == km,
                onSelected: (_) => app.updateSettings((p) => p.dailyGoal = km),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Nu ${app.progress.dailyGoal} km per dag. Een les is $kmPerLesson km, een ronde herhalen hooguit '
          '${reviewRound * (kmPerQuestion + kmReviewBonus)} km.',
          style: TextStyle(color: RoadColors.of(context).muted, height: 1.4),
        ),
      ],
    );
  }
}

Future<void> pickExamDate(BuildContext context) async {
  final app = AppScope.read(context);
  final today = dateOf(app.today);
  final planned = app.progress.examDate;
  final picked = await showDatePicker(
    context: context,
    helpText: 'Wanneer is je examen?',
    firstDate: today,
    lastDate: DateTime(today.year + 2, today.month, today.day),
    initialDate: planned != null && planned.compareTo(app.today) >= 0
        ? dateOf(planned)
        : dateOf(addDays(app.today, 42)),
  );
  if (picked != null) app.updateSettings((p) => p.examDate = dayKey(picked));
}

/// What to do until the exam, with a warning when it does not fit.
class ExamPlanNote extends StatelessWidget {
  const ExamPlanNote({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final date = app.progress.examDate;
    if (date == null) return const SizedBox();
    final plan = ExamPlan(
      today: app.today,
      examDate: date,
      lessonsLeft: app.content.units.expand((u) => u.lessons).where((l) => !app.lessonDone(l)).length,
    );
    final c = RoadColors.of(context);
    final warn = plan.status == PlanStatus.tooTight;
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: warn ? c.warnSoft : c.selected,
          borderRadius: BorderRadius.circular(12),
          border: warn ? Border.all(color: c.warn, width: 2) : null,
        ),
        child: Text(
          _text(context, plan, app.progress),
          style: TextStyle(color: warn ? c.warnText : c.ink, fontSize: 16, height: 1.4),
        ),
      ),
    );
  }

  String _text(BuildContext context, ExamPlan plan, Progress progress) {
    final days = 'Nog ${dagen(plan.daysLeft)}.';
    String lessons(int n) => n == 1 ? '1 les' : '$n lessen';
    switch (plan.status) {
      case PlanStatus.past:
        return 'Deze datum is geweest. Geslaagd? Gefeliciteerd! Moet je nog een keer, kies dan een nieuwe datum.';
      case PlanStatus.today:
        return 'Vandaag is je examen. Succes!';
      case PlanStatus.tooTight:
        return 'Nog ${lessons(plan.lessonsLeft)} in ${dagen(plan.daysLeft)}: dat past niet goed. '
            'Meer dan $maxLessonsPerDay nieuwe lessen per dag blijft slecht hangen. '
            'Vanaf ${fullDate(context, plan.earliestFit)} past het wel.';
      case PlanStatus.finalWeek:
        final first = plan.lessonsLeft == 0
            ? 'Geen nieuwe stof meer.'
            : 'Doe eerst je laatste ${plan.lessonsLeft == 1 ? 'les' : lessons(plan.lessonsLeft)}.';
        return '$days $first Herhaal elke dag en doe om de dag een proefexamen.';
      case PlanStatus.lessonsDone:
        return '$days Je lessen zijn klaar. Herhaal elke dag en doe elke week een proefexamen.';
      case PlanStatus.onTrack:
        final n = lessons(plan.lessonsPerWeek);
        final pace = plan.learnDays < 7 ? 'Doe $n in de komende ${dagen(plan.learnDays)}' : 'Doe $n per week';
        final goalTooLow = progress.dailyGoal * 7 < plan.lessonsPerWeek * kmPerLesson;
        return '$days $pace, dan houd je de laatste week vrij voor herhalen en proefexamens.'
            '${goalTooLow ? ' Daarvoor is je dagdoel nu te laag.' : ''}';
    }
  }
}
