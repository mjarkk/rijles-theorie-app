import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/question.dart';
import 'lesson.dart';

/// Takes the questions ready-made: a route builder runs again on every state
/// change and would pick new ones.
void openRound(BuildContext context, String title, List<Question> questions) {
  if (questions.isEmpty) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => LessonScreen(title: title, questions: questions),
    ),
  );
}

void openLesson(BuildContext context, Lesson lesson) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) =>
        LessonScreen(title: lesson.title, tips: lesson.tips, questions: [...lesson.questions], lesson: lesson),
  ),
);
