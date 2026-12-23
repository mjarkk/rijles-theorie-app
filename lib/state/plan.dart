import 'progress.dart';
import 'streak.dart';

/// Kept free of new lessons, for repeating and mock exams.
const finalWeekDays = 7;

/// More new lessons than this a day do not stick.
const maxLessonsPerDay = 2;

const readyMark = 47;
const readyExams = 3;

/// With fewer never-seen questions than this, an exam score says more about
/// memory than about insight.
const freshEnough = 10;

enum PlanStatus { past, today, tooTight, finalWeek, lessonsDone, onTrack }

class ExamPlan {
  const ExamPlan({required this.today, required this.examDate, required this.lessonsLeft});

  /// Day keys.
  final String today, examDate;
  final int lessonsLeft;

  int get daysLeft => daysBetween(today, examDate);

  /// Days in which new lessons are planned.
  int get learnDays => daysLeft > finalWeekDays ? daysLeft - finalWeekDays : 0;

  PlanStatus get status {
    if (daysLeft < 0) return PlanStatus.past;
    if (daysLeft == 0) return PlanStatus.today;
    if (daysLeft > finalWeekDays && lessonsLeft == 0) return PlanStatus.lessonsDone;
    if (lessonsLeft <= learnDays * maxLessonsPerDay && learnDays > 0) return PlanStatus.onTrack;
    // A few last lessons still go together with repeating.
    return lessonsLeft * 2 <= daysLeft ? PlanStatus.finalWeek : PlanStatus.tooTight;
  }

  int get lessonsPerWeek => learnDays < 7 ? lessonsLeft : (lessonsLeft * 7 / learnDays).ceil();

  String get earliestFit => addDays(today, (lessonsLeft / maxLessonsPerDay).ceil() + finalWeekDays);
}

enum Readiness { noExams, practice, close, ready }

/// Judged on the latest exams only: one lucky pass is no proof.
Readiness readiness(List<ExamResult> exams) {
  if (exams.isEmpty) return Readiness.noExams;
  if (exams.length < readyExams) return exams.last.passed ? Readiness.close : Readiness.practice;
  final last = exams.sublist(exams.length - readyExams);
  if (last.every((e) => e.correct >= readyMark)) return Readiness.ready;
  return last.every((e) => e.passed) ? Readiness.close : Readiness.practice;
}

bool mostlyKnownQuestions(List<ExamResult> exams) =>
    exams.isNotEmpty && exams.reversed.take(readyExams).every((e) => e.fresh < freshEnough);
