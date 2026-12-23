import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/reminder.dart';
import '../state/app_state.dart';
import '../state/plan.dart';
import '../state/progress.dart';
import '../state/streak.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/plan_pickers.dart';
import '../widgets/topic_bar.dart';
import 'home.dart' show freezeIcon;
import 'rounds.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final c = RoadColors.of(context);
    final lessons = app.content.units.expand((u) => u.lessons);
    final date = app.progress.examDate;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Centered(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _ReadinessCard(),
            const _Heading('Examendatum'),
            if (date == null)
              Text('Vul je datum in, dan zie je hoeveel lessen per week je nodig hebt.', style: text.bodyLarge)
            else
              const ExamPlanNote(),
            const SizedBox(height: 12),
            RoadButton(
              date == null ? 'Kies je examendatum' : fullDate(context, date),
              icon: Icons.event,
              tone: ButtonTone.plain,
              onPressed: () => pickExamDate(context),
            ),
            if (date != null)
              TextButton(
                onPressed: () => app.updateSettings((p) => p.examDate = null),
                child: const Text('Datum weghalen'),
              ),
            _Heading('${dagen(app.streak)} op rij'),
            Text(_streakLine(app), style: text.bodyLarge),
            const SizedBox(height: 12),
            const RoadCard(child: StreakCalendar()),
            const SizedBox(height: 12),
            RoadCard(
              child: Row(
                children: [
                  Icon(freezeIcon, size: 32, color: c.selectedMark),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Pechhulp: ${app.progress.freezes} van $maxFreezes. Redt je streak vanzelf als je een dag mist. '
                      'Je verdient er een bij elke $freezeEvery dagen op rij.',
                      style: text.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
            const _Heading('Tot nu toe'),
            _Line('Lessen gehaald', '${lessons.where(app.lessonDone).length} van ${lessons.length}'),
            _Line('Totaal gereden', '${app.progress.totalKm} km'),
            _Line('Vragen geoefend', '${app.progress.cards.length}'),
            const _Heading('Dagdoel'),
            const DailyGoalPicker(),
            if (Reminder.supported) ...[const _Heading('Herinnering'), const ReminderSettings()],
            const _Heading('Weergave'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in const {'system': 'Systeem', 'light': 'Licht', 'dark': 'Donker'}.entries)
                  ChoiceChip(
                    label: Text(m.value),
                    selected: app.progress.themeMode == m.key,
                    onSelected: (_) => app.updateSettings((p) => p.themeMode = m.key),
                  ),
              ],
            ),
            const _Heading('Je gegevens'),
            Text(
              'Je voortgang staat alleen op dit apparaat. Exporteren kopieert haar als tekst, om te bewaren of op een '
              'ander toestel te importeren.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            RoadButton(
              'Exporteren',
              icon: Icons.upload,
              tone: ButtonTone.plain,
              onPressed: () => _export(context, app),
            ),
            const SizedBox(height: 10),
            RoadButton(
              'Importeren',
              icon: Icons.download,
              tone: ButtonTone.plain,
              onPressed: () => _import(context, app),
            ),
            const SizedBox(height: 10),
            RoadButton(
              'Voortgang wissen',
              icon: Icons.delete_outline,
              tone: ButtonTone.danger,
              onPressed: () => _reset(context, app),
            ),
            const SizedBox(height: 28),
            Text(
              'Rijles is een oefenapp en geen officiële CBR-uitgave. De vragen zijn zelf geschreven; '
              'bij twijfel gelden de wet en de informatie op cbr.nl.',
              style: TextStyle(color: c.muted, height: 1.4),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => showLicensePage(context: context, applicationName: 'Rijles'),
                child: const Text('Licenties'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _streakLine(AppState app) {
    if (app.activeToday) return 'Vandaag is binnen. Je record is ${dagen(app.longest)}.';
    if (app.streak > 0) return 'Vandaag nog één ronde, dan loopt je streak door.';
    if (app.longest > 0) return 'Je record staat op ${dagen(app.longest)}. Met één ronde begint een nieuwe streak.';
    return 'Met één les begint je streak.';
  }

  Future<void> _export(BuildContext context, AppState app) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: app.exportProgress()));
      _say(messenger, 'Gekopieerd. Plak het ergens waar je het terugvindt, zoals een bericht aan jezelf.');
    } on Object catch (_) {
      _say(messenger, 'Kopiëren lukt hier niet.');
    }
  }

  Future<void> _import(BuildContext context, AppState app) async {
    final messenger = ScaffoldMessenger.of(context);
    final previous = app.exportProgress();
    if (await showDialog<bool>(context: context, builder: (_) => ImportDialog(app)) ?? false) {
      _say(
        messenger,
        'Voortgang geïmporteerd.',
        action: SnackBarAction(label: 'Ongedaan maken', onPressed: () => app.importProgress(previous)),
      );
    }
  }

  Future<void> _reset(BuildContext context, AppState app) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Alle voortgang wissen?'),
        content: const Text(
          'Je streak, lessen, kilometers en examens verdwijnen. Dit kan niet ongedaan worden gemaakt.',
        ),
        actions: [
          RoadButton('Bewaren', onPressed: () => Navigator.pop(context, false)),
          const SizedBox(height: 10),
          RoadButton('Wissen', tone: ButtonTone.danger, onPressed: () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (ok ?? false) app.reset();
  }
}

void _say(ScaffoldMessengerState messenger, String text, {SnackBarAction? action}) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text), action: action, duration: const Duration(seconds: 8), persist: false));

class _Heading extends StatelessWidget {
  const _Heading(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 10),
    child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: MergeSemantics(
      child: Row(
        children: [
          Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyLarge)),
          const SizedBox(width: 12),
          Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ],
      ),
    ),
  );
}

class _ReadinessCard extends StatelessWidget {
  const _ReadinessCard();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final c = RoadColors.of(context);
    final exams = app.progress.exams;
    final verdict = readiness(exams);
    final started = app.content.units.where((u) => u.lessons.any(app.lessonDone)).toList()
      ..sort((a, b) => app.mastery(a).compareTo(app.mastery(b)));
    final weakest = started.isEmpty || app.mastery(started.first) >= 1 ? null : started.first;
    final (icon, color) = switch (verdict) {
      Readiness.ready => (Icons.verified, c.goodMark),
      Readiness.close => (Icons.trending_up, c.warn),
      _ => (Icons.school, c.selectedMark),
    };
    return RoadCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text('Klaar voor het examen?', style: text.titleLarge)),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 30, color: color),
              const SizedBox(width: 12),
              Expanded(child: Text(_advice(verdict, app), style: text.bodyLarge)),
            ],
          ),
          if (exams.isNotEmpty) ...[
            const SizedBox(height: 18),
            _SubHeading('Laatste proefexamens', 'Het streepje staat bij $examPassMark, genoeg om te slagen.'),
            for (final exam in exams.reversed.take(5)) _ExamBar(exam),
          ],
          const SizedBox(height: 18),
          const _SubHeading('Per onderwerp', 'Hoeveel van de lesvragen je kent.'),
          for (final unit in app.content.units)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: TopicBar(
                  title: unit.title,
                  count: '${(app.mastery(unit) * 100).round()}%',
                  value: app.mastery(unit),
                ),
              ),
            ),
          if (weakest != null) ...[
            const SizedBox(height: 14),
            RoadButton(
              'Oefen ${weakest.title}',
              tone: ButtonTone.plain,
              onPressed: () => openRound(context, weakest.title, app.unitRound(weakest)),
            ),
          ],
        ],
      ),
    );
  }

  String _advice(Readiness verdict, AppState app) {
    final progress = app.progress;
    final booked = progress.examDate != null;
    final advice = switch (verdict) {
      Readiness.noExams =>
        'Dat weten we na je eerste proefexamen. '
            '${app.nextLesson == null ? 'Je lessen zijn klaar, dus dit is het moment.' : 'Doe er een als je de meeste lessen hebt gehad.'}',
      Readiness.practice =>
        'Nog niet. Je hebt $examPassMark van de $examQuestions nodig en haalt dat nog niet elke keer.',
      Readiness.close => 'Bijna. Haal drie keer achter elkaar $readyMark of meer, dan heb je speling voor de zenuwen.',
      Readiness.ready =>
        'Ja. Je haalde drie keer achter elkaar $readyMark of meer. '
            '${booked ? 'Blijf herhalen tot je examen.' : 'Dit is een goed moment om je examen te boeken.'}',
    };
    return mostlyKnownQuestions(progress.exams)
        ? '$advice Let op: in je laatste examens zaten vooral vragen die je al kende. Bij het CBR zijn ze nieuw.'
        : advice;
  }
}

class _SubHeading extends StatelessWidget {
  const _SubHeading(this.title, this.body);
  final String title, body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ),
        Text(body, style: TextStyle(color: RoadColors.of(context).muted, height: 1.35)),
      ],
    ),
  );
}

class _ExamBar extends StatelessWidget {
  const _ExamBar(this.exam);
  final ExamResult exam;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final day = MaterialLocalizations.of(context).formatShortMonthDay(dateOf(exam.day));
    return Semantics(
      container: true,
      label: '$day: ${exam.correct} van ${exam.total}, ${exam.passed ? 'geslaagd' : 'gezakt'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  exam.passed ? Icons.check_circle : Icons.cancel,
                  size: 18,
                  color: exam.passed ? c.goodMark : c.badMark,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(day)),
                Text('${exam.correct}/${exam.total}', style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 4),
            Stack(
              clipBehavior: Clip.none,
              children: [
                RoadProgress(exam.correct / exam.total, height: 10, color: exam.passed ? c.goodMark : c.badMark),
                const Positioned.fill(
                  top: -3,
                  bottom: -3,
                  child: Align(alignment: Alignment(examPassMark / examQuestions * 2 - 1, 0), child: _PassMark()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PassMark extends StatelessWidget {
  const _PassMark();

  @override
  Widget build(BuildContext context) => Container(
    width: 5,
    decoration: BoxDecoration(
      color: RoadColors.of(context).ink,
      border: Border.symmetric(vertical: BorderSide(color: RoadColors.of(context).card)),
    ),
  );
}

/// One month of practice days, back to the first one.
class StreakCalendar extends StatefulWidget {
  const StreakCalendar({super.key});

  @override
  State<StreakCalendar> createState() => _StreakCalendarState();
}

class _StreakCalendarState extends State<StreakCalendar> {
  /// 0 is this month, -1 the one before.
  var _offset = 0;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = RoadColors.of(context);
    final today = dateOf(app.today);
    final month = DateTime.utc(today.year, today.month + _offset);
    final active = app.progress.activeDays, frozen = app.progress.frozenDays;
    final oldest = {...active, app.today}.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    final days = [
      for (var d = 1; d <= DateTime.utc(month.year, month.month + 1, 0).day; d++)
        dayKey(DateTime.utc(month.year, month.month, d)),
    ];
    final cells = <Widget>[
      for (final name in const ['ma', 'di', 'wo', 'do', 'vr', 'za', 'zo'])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            name,
            style: TextStyle(color: c.muted, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      for (var i = 1; i < month.weekday; i++) const SizedBox(),
      for (final (i, key) in days.indexed)
        _Day(i + 1, active: active.contains(key), frozen: frozen.contains(key), today: key == app.today),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox());
    }
    String daysIn(Set<String> set) => [
      for (final (i, key) in days.indexed)
        if (set.contains(key)) '${i + 1}',
    ].join(', ');
    final title = MaterialLocalizations.of(context).formatMonthYear(month);
    final activeText = daysIn(active), frozenText = daysIn(frozen);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Vorige maand',
              icon: const Icon(Icons.chevron_left),
              onPressed: oldest.compareTo(days.first) < 0 ? () => setState(() => _offset--) : null,
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
              ),
            ),
            IconButton(
              tooltip: 'Volgende maand',
              icon: const Icon(Icons.chevron_right),
              onPressed: _offset < 0 ? () => setState(() => _offset++) : null,
            ),
          ],
        ),
        Semantics(
          container: true,
          label:
              '${activeText.isEmpty ? 'Niet geoefend in $title.' : 'Geoefend op $activeText.'}'
              '${frozenText.isEmpty ? '' : ' Pechhulp op $frozenText.'}',
          excludeSemantics: true,
          child: Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              for (var i = 0; i < cells.length; i += 7)
                TableRow(children: [for (final cell in cells.sublist(i, i + 7)) Center(child: cell)]),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ExcludeSemantics(
          child: Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _Legend(BoxDecoration(shape: BoxShape.circle, color: c.yellow), 'Geoefend'),
              _Legend(BoxDecoration(shape: BoxShape.circle, color: c.signBlue), 'Pechhulp'),
              _Legend(
                BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: c.ink, width: 2),
                ),
                'Vandaag',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(this.day, {required this.active, required this.frozen, required this.today});
  final int day;
  final bool active, frozen, today;

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    return Padding(
      padding: const EdgeInsets.all(2),
      child: AspectRatio(
        aspectRatio: 1,
        child: Center(
          child: Container(
            constraints: BoxConstraints.tight(Size.square(MediaQuery.textScalerOf(context).scale(34))),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active
                  ? c.yellow
                  : frozen
                  ? c.signBlue
                  : null,
              border: today ? Border.all(color: c.ink, width: 2) : null,
            ),
            child: FittedBox(
              child: Text(
                '$day',
                style: TextStyle(
                  fontSize: 15,
                  height: 1.2,
                  fontWeight: active || frozen ? FontWeight.w800 : FontWeight.w400,
                  color: active
                      ? RoadColors.onYellow
                      : frozen
                      ? Colors.white
                      : c.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.mark, this.label);
  final Decoration mark;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 14, height: 14, decoration: mark),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class ReminderSettings extends StatelessWidget {
  const ReminderSettings({super.key});

  static const _suggested = 19 * 60 + 30;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final minutes = app.progress.reminderMinutes;
    final time = TimeOfDay(hour: (minutes ?? _suggested) ~/ 60, minute: (minutes ?? _suggested) % 60);
    void save(int? value) => app.updateSettings((p) => p.reminderMinutes = value);

    Future<void> toggle(bool on) async {
      if (!on) return save(null);
      final messenger = ScaffoldMessenger.of(context);
      if (await Reminder.requestPermission()) {
        save(_suggested);
      } else {
        _say(messenger, 'Meldingen staan uit. Zet ze voor Rijles aan bij de instellingen van je telefoon.');
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Elke dag een herinnering'),
          subtitle: const Text('Alleen als je die dag nog niet hebt geoefend.'),
          value: minutes != null,
          onChanged: toggle,
        ),
        if (minutes != null) ...[
          RoadButton(
            'Om ${time.format(context)}',
            icon: Icons.schedule,
            tone: ButtonTone.plain,
            onPressed: () async {
              final picked = await showTimePicker(context: context, initialTime: time);
              if (picked != null) save(picked.hour * 60 + picked.minute);
            },
          ),
          const SizedBox(height: 8),
          Text(
            'Geen melding gekregen? Kijk of meldingen voor Rijles aanstaan op je telefoon.',
            style: TextStyle(color: RoadColors.of(context).muted, height: 1.4),
          ),
        ],
      ],
    );
  }
}

/// Pops true when the pasted progress replaced the current one.
class ImportDialog extends StatefulWidget {
  const ImportDialog(this.app, {super.key});
  final AppState app;

  @override
  State<ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<ImportDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _paste();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text ?? '';
      if (mounted && _text.text.isEmpty && text.contains('"kmByDay"')) setState(() => _text.text = text);
    } on Object catch (_) {
      // Browsers may refuse; pasting by hand still works.
    }
  }

  void _replace() {
    try {
      widget.app.importProgress(_text.text);
      Navigator.of(context).pop(true);
    } on FormatException {
      setState(() => _error = 'Dit is geen voortgang van Rijles.');
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Voortgang importeren?'),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Dit vervangt wat er nu op dit apparaat staat: ${dagen(widget.app.streak)} streak en '
          '${widget.app.progress.lessons.length} gehaalde lessen.',
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _text,
          minLines: 2,
          maxLines: 4,
          onChanged: (_) => setState(() => _error = null),
          decoration: InputDecoration(
            labelText: 'Plak je kopie hier',
            errorText: _error,
            errorMaxLines: 3,
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    ),
    actions: [
      RoadButton('Annuleren', onPressed: () => Navigator.of(context).pop(false)),
      const SizedBox(height: 10),
      RoadButton('Vervangen', tone: ButtonTone.danger, onPressed: _text.text.trim().isEmpty ? null : _replace),
    ],
  );
}
