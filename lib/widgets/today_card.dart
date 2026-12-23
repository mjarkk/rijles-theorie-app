import 'package:flutter/material.dart';

import '../models/course.dart';
import '../screens/rounds.dart';
import '../state/app_state.dart';
import '../state/plan.dart';
import '../state/progress.dart';
import '../state/streak.dart';
import '../theme.dart';
import 'common.dart';

typedef _Advice = ({IconData icon, String title, String why, VoidCallback start});

/// The one thing to do now. Only advice: every open lesson stays available.
class TodayCard extends StatelessWidget {
  const TodayCard({super.key, required this.onOpenExam, this.compact = false});
  final VoidCallback onOpenExam;

  /// Leaves out the reason, for screens with little room.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final advice = _advice(context, app);
    const ink = RoadColors.onYellow;
    return RoadCard(
      color: RoadColors.of(context).yellow,
      borderColor: RoadColors.of(context).yellowEdge,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      onTap: advice.start,
      child: Row(
        children: [
          Icon(advice.icon, size: 30, color: ink),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  app.kmToday >= app.progress.dailyGoal ? 'Dagdoel gehaald. Zin in nog een?' : 'Vandaag',
                  style: const TextStyle(color: ink, fontSize: 13, fontWeight: FontWeight.w600, height: 1.3),
                ),
                Text(
                  advice.title,
                  style: const TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.w800, height: 1.25),
                ),
                if (!compact) Text(advice.why, style: const TextStyle(color: ink, fontSize: 14, height: 1.35)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 30, color: ink),
        ],
      ),
    );
  }

  _Advice _advice(BuildContext context, AppState app) {
    if (app.openDraft case final draft?) {
      return (
        icon: Icons.timer,
        title: 'Je proefexamen staat nog open',
        why: draft.deadline.isAfter(app.now())
            ? '${draft.answers.length} van ${draft.questions.length} beantwoord. De tijd loopt door.'
            : 'De tijd is om. Bekijk je uitslag.',
        start: onOpenExam,
      );
    }
    final intro = _intro(app);
    switch (app.nextStep) {
      case NextStep.review:
        final due = app.dueCount;
        final n = due < reviewRound ? due : reviewRound;
        return (
          icon: Icons.replay,
          title: n == 1 ? '1 vraag herhalen' : '$n vragen herhalen',
          why:
              '$intro${due >= reviewFirstFrom ? 'Er staan er $due klaar. Eerst herhalen, dan blijft het hangen. '
                        'Een nieuwe les mag ook.' : 'Precies op tijd, vlak voordat je ze vergeet.'}',
          start: () => openRound(context, 'Slim herhalen', app.dueQuestions()),
        );
      case NextStep.lesson:
        final lesson = app.nextLesson!;
        return (
          icon: Icons.play_arrow_rounded,
          title: 'Volgende les: ${lesson.title}',
          why: '$intro${_place(app, lesson)}',
          start: () => openLesson(context, lesson),
        );
      case NextStep.exam:
        final exams = app.progress.exams;
        return (
          icon: Icons.timer,
          title: 'Doe een proefexamen',
          why:
              '$intro${exams.isEmpty ? 'Alle lessen zijn klaar. Kijk hoe je ervoor staat.' : 'Je laatste score was ${exams.last.correct}. Je hebt er $examPassMark nodig.'}',
          start: onOpenExam,
        );
    }
  }

  String _place(AppState app, Lesson lesson) {
    if (app.progress.lessons.isEmpty) return 'Eerst korte uitleg, dan ${lesson.questions.length} vragen.';
    final unit = app.content.units.firstWhere((u) => u.lessons.contains(lesson));
    return 'Les ${unit.lessons.indexOf(lesson) + 1} van ${unit.lessons.length} in ${unit.title}.';
  }

  String _intro(AppState app) {
    if (app.progress.examDate case final date?) {
      final days = daysBetween(app.today, date);
      if (days == 0) return 'Vandaag is je examen. Succes! ';
      if (days > 0 && days <= finalWeekDays) return 'Nog ${dagen(days)} tot je examen. ';
    }
    if (app.streak == 0 && app.longest >= 2) {
      return 'Je record staat op ${dagen(app.longest)}. Vandaag begint een nieuwe streak. ';
    }
    return '';
  }
}
