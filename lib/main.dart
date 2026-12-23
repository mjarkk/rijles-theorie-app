import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/content.dart';
import 'screens/home.dart';
import 'services/launch_theme.dart';
import 'services/reminder.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final prefs = await SharedPreferences.getInstance();
    final content = await Content.load(rootBundle);
    final state = AppState(content: content, prefs: prefs);
    void syncSystem() {
      Reminder.sync(state);
      LaunchTheme.sync(state);
    }

    state.addListener(syncSystem);
    syncSystem();
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(const ['Overpass'], await rootBundle.loadString('assets/fonts/OFL.txt'));
    });
    runApp(RijlesApp(state: state));
  } on Object catch (error, stack) {
    FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack));
    runApp(StartupError('$error'));
  }
}

class StartupError extends StatelessWidget {
  const StartupError(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
    locale: const Locale('nl'),
    supportedLocales: const [Locale('nl')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: buildTheme(Brightness.light),
    home: Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Rijles kan niet starten.\n\nJe voortgang is niet gewist. '
            'Installeer de app opnieuw over deze heen, zonder hem eerst te verwijderen.\n\n$message',
          ),
        ),
      ),
    ),
  );
}

class RijlesApp extends StatefulWidget {
  const RijlesApp({super.key, required this.state});
  final AppState state;

  @override
  State<RijlesApp> createState() => _RijlesAppState();
}

class _RijlesAppState extends State<RijlesApp> {
  late final _lifecycle = AppLifecycleListener(onResume: widget.state.refreshDay);

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: widget.state,
    child: Builder(
      builder: (context) => MaterialApp(
        title: 'Rijles',
        locale: const Locale('nl'),
        supportedLocales: const [Locale('nl')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ThemeMode.values.byName(AppScope.of(context).progress.themeMode),
        home: const HomeScreen(),
      ),
    ),
  );
}
