import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../state/streak.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/info_sheet.dart';
import 'exam.dart';
import 'intro.dart';
import 'practice.dart';
import 'profile.dart';
import 'route_map.dart';

/// From here on there is room for the navigation beside the page.
const _railFrom = 840.0;

const freezeIcon = Icons.build_circle;

typedef _Destination = ({IconData icon, IconData selected, String label});

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _exam = 2;
  static const _destinations = <_Destination>[
    (icon: Icons.route_outlined, selected: Icons.route, label: 'Route'),
    (icon: Icons.replay, selected: Icons.replay, label: 'Oefenen'),
    (icon: Icons.timer_outlined, selected: Icons.timer, label: 'Examen'),
    (icon: Icons.person_outline, selected: Icons.person, label: 'Profiel'),
  ];

  var _tab = 0;

  /// Someone who practised before the introduction existed needs none.
  bool _isNew(AppState app) => !app.progress.introSeen && app.progress.kmByDay.isEmpty && app.progress.cards.isEmpty;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppScope.of(context).freezesJustUsed > 0 && (ModalRoute.isCurrentOf(context) ?? true)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tellFreeze());
    }
  }

  void _tellFreeze() {
    if (!mounted) return;
    final app = AppScope.read(context);
    final days = app.freezesJustUsed;
    if (days == 0) return;
    final left = app.progress.freezes;
    app.acknowledgeFreeze();
    showInfoSheet(
      context,
      icon: freezeIcon,
      color: RoadColors.of(context).selectedMark,
      title: 'Pechhulp heeft je streak gered',
      text:
          'Je miste ${dagen(days)}, maar je streak staat nog op ${dagen(app.streak)}. '
          '${left == 0 ? 'Je pechhulp is nu op. Na $freezeEvery dagen op rij heb je er weer een.' : 'Je hebt nog $left pechhulp over.'}',
      button: 'Verder',
    );
  }

  Widget _icon(_Destination d, {required bool selected, required int due}) {
    final icon = Icon(selected ? d.selected : d.icon);
    if (d.label != 'Oefenen' || due == 0) return icon;
    return Badge(
      label: Text(due > 99 ? '99+' : '$due', semanticsLabel: '$due te herhalen'),
      offset: const Offset(16, -8),
      backgroundColor: RoadColors.of(context).bad,
      textColor: Colors.white,
      child: icon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (_isNew(app)) return const IntroScreen();
    final due = app.dueCount;
    final rail = MediaQuery.sizeOf(context).width >= _railFrom;
    void show(int tab) => setState(() => _tab = tab);
    final page = Column(
      children: [
        const _TopBar(),
        Expanded(
          child: IndexedStack(
            index: _tab,
            children: [
              RouteMapScreen(onOpenExam: () => show(_exam)),
              const PracticeScreen(),
              const ExamIntroScreen(),
              const ProfileScreen(),
            ],
          ),
        ),
      ],
    );
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) show(0);
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: rail
              ? Row(
                  children: [
                    NavigationRail(
                      scrollable: true,
                      backgroundColor: RoadColors.of(context).card,
                      indicatorColor: RoadColors.of(context).selected,
                      labelType: NavigationRailLabelType.all,
                      minWidth: 96,
                      selectedLabelTextStyle: _railLabel(context),
                      unselectedLabelTextStyle: _railLabel(context),
                      selectedIndex: _tab,
                      onDestinationSelected: show,
                      destinations: [
                        for (final d in _destinations)
                          NavigationRailDestination(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            icon: _icon(d, selected: false, due: due),
                            selectedIcon: _icon(d, selected: true, due: due),
                            label: Text(d.label),
                          ),
                      ],
                    ),
                    Expanded(child: page),
                  ],
                )
              : page,
        ),
        bottomNavigationBar: rail
            ? null
            : NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: show,
                destinations: [
                  for (final d in _destinations)
                    NavigationDestination(
                      icon: _icon(d, selected: false, due: due),
                      selectedIcon: _icon(d, selected: true, due: due),
                      label: d.label,
                    ),
                ],
              ),
      ),
    );
  }

  TextStyle _railLabel(BuildContext context) =>
      TextStyle(fontFamily: 'Overpass', fontSize: 14, fontWeight: FontWeight.w600, color: RoadColors.of(context).ink);
}

/// Streak, pechhulp and today's km. Each part explains itself when tapped.
class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = RoadColors.of(context);
    final goal = app.progress.dailyGoal;
    final freezes = app.progress.freezes;
    final reached = app.kmToday >= goal;
    const number = TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.2);
    return Centered(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Row(
          children: [
            _TopBarButton(
              label: 'Streak: ${dagen(app.streak)}${app.activeToday ? '' : ', vandaag nog niet geoefend'}',
              onTap: () => showInfoSheet(
                context,
                icon: Icons.local_fire_department,
                color: app.activeToday ? RoadColors.flame : c.muted,
                title: 'Streak: ${dagen(app.streak)}',
                text: _streakText(app),
              ),
              child: Row(
                children: [
                  Icon(Icons.local_fire_department, size: 28, color: app.activeToday ? RoadColors.flame : c.muted),
                  const SizedBox(width: 4),
                  Text('${app.streak}', style: number),
                ],
              ),
            ),
            _TopBarButton(
              label: 'Pechhulp: $freezes van $maxFreezes',
              onTap: () => showInfoSheet(
                context,
                icon: freezeIcon,
                color: c.selectedMark,
                title: 'Pechhulp: $freezes van $maxFreezes',
                text:
                    'Mis je een dag, dan redt pechhulp je streak vanzelf. '
                    'Je verdient er een bij elke $freezeEvery dagen op rij, tot je er $maxFreezes hebt.',
              ),
              child: Row(
                children: [
                  Icon(freezeIcon, size: 24, color: freezes > 0 ? c.selectedMark : c.muted),
                  const SizedBox(width: 4),
                  Text('$freezes', style: number),
                ],
              ),
            ),
            Expanded(
              child: _TopBarButton(
                label: 'Vandaag ${app.kmToday} van $goal km${reached ? ', dagdoel gehaald' : ''}',
                onTap: () => showInfoSheet(
                  context,
                  icon: Icons.flag,
                  color: reached ? c.goodMark : c.muted,
                  title: '${app.kmToday} van $goal km vandaag',
                  text:
                      'Elke vraag is $kmPerQuestion km. Was de vraag aan herhaling toe, dan krijg je '
                      '$kmReviewBonus km extra. Je dagdoel pas je aan bij Profiel.',
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text('${app.kmToday}/$goal km', style: number.copyWith(fontSize: 15)),
                    ),
                    const SizedBox(height: 3),
                    RoadProgress(app.kmToday / goal, color: reached ? c.goodMark : c.yellow, height: 12),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _streakText(AppState app) {
    const rule = 'Een les, oefenronde of proefexamen per dag is genoeg.';
    final record = app.longest > app.streak ? ' Je record is ${dagen(app.longest)}.' : '';
    if (app.activeToday) return 'Vandaag is binnen. $rule$record';
    if (app.streak > 0) return 'Vandaag nog één ronde, dan loopt je streak door. $rule$record';
    return 'Begin vandaag met één ronde. $rule$record';
  }
}

class _TopBarButton extends StatelessWidget {
  const _TopBarButton({required this.label, required this.onTap, required this.child});
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: label,
    onTapHint: 'uitleg',
    onTap: onTap,
    excludeSemantics: true,
    child: FocusRing(
      radius: 12,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52, minWidth: 52),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: child),
          ),
        ),
      ),
    ),
  );
}
