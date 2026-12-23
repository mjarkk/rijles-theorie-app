import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/landscape.dart';
import '../widgets/plan_pickers.dart';

/// First run: what it is, exam date, daily goal.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  static const _steps = 3;
  var _step = 0;

  void _done() => AppScope.read(context).updateSettings((p) => p.introSeen = true);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final last = _step == _steps - 1;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: Scaffold(
        body: SafeArea(
          child: Centered(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(child: Text('Stap ${_step + 1} van $_steps', style: text.titleMedium)),
                      TextButton(onPressed: _done, child: const Text('Overslaan')),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey(_step),
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Journey(_step / (_steps - 1)),
                        const SizedBox(height: 20),
                        ...switch (_step) {
                          0 => [
                            _title('Welkom bij Rijles'),
                            const _Point(
                              Icons.route,
                              'Korte lessen, van voorrang tot verlichting. Elke dag een stukje.',
                            ),
                            const _Point(Icons.replay, 'Vragen komen terug vlak voordat je ze vergeet.'),
                            const _Point(Icons.timer, 'Proefexamens zoals bij het CBR: 50 vragen, 44 goed.'),
                          ],
                          1 => [
                            _title('Weet je al wanneer je examen is?'),
                            Text(
                              'Dan rekenen we uit hoeveel lessen per week je nodig hebt. Later invullen kan ook, bij Profiel.',
                              style: text.bodyLarge,
                            ),
                            const SizedBox(height: 16),
                            RoadButton(
                              app.progress.examDate == null
                                  ? 'Kies je examendatum'
                                  : fullDate(context, app.progress.examDate!),
                              icon: Icons.event,
                              tone: ButtonTone.plain,
                              onPressed: () => pickExamDate(context),
                            ),
                            const SizedBox(height: 12),
                            const ExamPlanNote(),
                          ],
                          _ => [
                            _title('Hoeveel wil je per dag doen?'),
                            Text('Liever elke dag een beetje dan alles op zondag.', style: text.bodyLarge),
                            const SizedBox(height: 16),
                            const DailyGoalPicker(),
                          ],
                        },
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                  child: RoadButton(
                    last ? 'Naar de route' : 'Verder',
                    tone: last ? ButtonTone.yellow : ButtonTone.blue,
                    onPressed: last ? _done : () => setState(() => _step++),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Semantics(
      header: true,
      liveRegion: true,
      child: LargeText(child: Text(title, style: Theme.of(context).textTheme.headlineMedium)),
    ),
  );
}

class _Point extends StatelessWidget {
  const _Point(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 28, color: RoadColors.of(context).selectedMark),
        const SizedBox(width: 14),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
      ],
    ),
  );
}

/// The learner's car, further along the road at every step.
class _Journey extends StatelessWidget {
  const _Journey(this.progress);
  final double progress;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: progress),
        duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 900),
        curve: Curves.easeInOut,
        builder: (context, v, _) => SizedBox(
          height: 170,
          width: double.infinity,
          child: CustomPaint(painter: _JourneyPainter(v, LandscapeColors.of(context))),
        ),
      ),
    ),
  );
}

class _JourneyPainter extends CustomPainter {
  _JourneyPainter(this.progress, this.colors);
  final double progress;
  final LandscapeColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    // Lying down: the road of the map runs from top to bottom.
    canvas
      ..translate(0, size.height)
      ..rotate(-1.5707963267948966);
    final lying = Size(size.height, size.width);
    final road = RoadPath(
      x: lying.width / 2,
      straight: 0,
      stops: [Offset(lying.width * .36, lying.height * .34), Offset(lying.width * .64, lying.height * .68)],
      height: lying.height,
    );
    LandscapePainter(
      road: road,
      colors: colors,
      seed: 3,
      scenery: Scenery.village,
      finishAt: road.length - 34,
    ).paint(canvas, lying);
    final at = road.at(44 + (road.length - 132) * progress);
    paintLearnerCar(canvas, at.position, at.angle, lights: colors.night);
  }

  @override
  bool shouldRepaint(_JourneyPainter old) => old.progress != progress || old.colors != colors;
}
