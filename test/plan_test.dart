import 'package:flutter_test/flutter_test.dart';
import 'package:rijles_app/state/plan.dart';
import 'package:rijles_app/state/progress.dart';
import 'package:rijles_app/state/streak.dart';

const today = '2026-12-01';

ExamPlan plan(int days, int lessons) => ExamPlan(today: today, examDate: addDays(today, days), lessonsLeft: lessons);

ExamResult exam(int correct, {int fresh = 20}) => ExamResult(day: today, correct: correct, total: 50, fresh: fresh);

void main() {
  test('plan houdt de laatste week vrij', () {
    expect(plan(35, 20).status, PlanStatus.onTrack);
    expect(plan(35, 20).lessonsPerWeek, 5);
    expect(plan(11, 4).status, PlanStatus.onTrack);
    expect(plan(11, 4).lessonsPerWeek, 4, reason: 'minder dan een week om te leren: alles in die dagen');
  });

  test('plan per situatie', () {
    expect(plan(-1, 5).status, PlanStatus.past);
    expect(plan(0, 5).status, PlanStatus.today);
    expect(plan(6, 0).status, PlanStatus.finalWeek);
    expect(plan(6, 2).status, PlanStatus.finalWeek);
    expect(plan(6, 10).status, PlanStatus.tooTight);
    expect(plan(20, 0).status, PlanStatus.lessonsDone);
    expect(plan(8, 4).status, PlanStatus.finalWeek, reason: 'vier lessen passen niet in de ene leerdag');
  });

  test('een te krappe datum past wel vanaf de voorgestelde dag, en een dag eerder niet', () {
    for (var lessons = 1; lessons <= 42; lessons++) {
      for (var days = 1; days < 40; days++) {
        final p = plan(days, lessons);
        if (p.status != PlanStatus.tooTight) continue;
        expect(p.earliestFit.compareTo(p.examDate), greaterThan(0));
        expect(
          ExamPlan(today: today, examDate: p.earliestFit, lessonsLeft: lessons).status,
          PlanStatus.onTrack,
          reason: '$lessons lessen in $days dagen',
        );
      }
    }
  });

  test('klaar pas na drie examens op rij met 47 of meer', () {
    expect(readiness([]), Readiness.noExams);
    expect(readiness([exam(50)]), Readiness.close);
    expect(readiness([exam(30)]), Readiness.practice);
    expect(readiness([exam(47), exam(48), exam(47)]), Readiness.ready);
    expect(readiness([exam(30), exam(47), exam(48), exam(47)]), Readiness.ready);
    expect(readiness([exam(50), exam(50), exam(44)]), Readiness.close);
    expect(readiness([exam(50), exam(43), exam(50)]), Readiness.practice);
  });

  test('waarschuwt als de examens vooral bekende vragen hadden', () {
    expect(mostlyKnownQuestions([]), isFalse);
    expect(mostlyKnownQuestions([exam(47, fresh: 3), exam(48, fresh: 2)]), isTrue);
    expect(mostlyKnownQuestions([exam(47, fresh: 3), exam(48, fresh: 25)]), isFalse);
  });
}
