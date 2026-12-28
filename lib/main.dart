import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/access.dart';
import 'screens/navigation_shell.dart';
import 'screens/restore_diary.dart';
import 'screens/splash_screen.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Future.wait([store.open(), store.loadVersion()]);
  runApp(PeakItApp(key: UniqueKey()));
}

class PeakItApp extends StatelessWidget {
  const PeakItApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: appNavigator,
    title: 'PEAK-IT',
    builder: (_, child) => live(
      () => CardOutlines(
        enabled: diary.cardOutlines,
        child: GlassStyle(values: diary.glass, child: child!),
      ),
    ),
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: messages,
    locale: const Locale('ru'),
    supportedLocales: const [Locale('ru')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      splashFactory: InkRipple.splashFactory,
      scaffoldBackgroundColor: AppColors.background,
      fontFamily: 'Roboto',
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (context) => const GlassPanel(
          radius: 21,
          raised: true,
          child: SizedBox.square(
            dimension: 42,
            child: Icon(Icons.arrow_back_rounded, size: 21),
          ),
        ),
      ),
      colorScheme: const ColorScheme.dark(
        primary: orange,
        onPrimary: Colors.black,
        primaryContainer: orange,
        onPrimaryContainer: Colors.black,
        secondary: orange,
        onSecondary: Colors.black,
        secondaryContainer: AppColors.panel,
        onSecondaryContainer: Colors.white,
        tertiary: AppColors.yellow,
        error: red,
        onError: Colors.white,
        surface: AppColors.background,
        onSurface: AppColors.text,
        onSurfaceVariant: muted,
        surfaceContainerLowest: AppColors.background,
        surfaceContainerLow: AppColors.card,
        surfaceContainer: AppColors.card,
        surfaceContainerHigh: AppColors.panel,
        surfaceContainerHighest: AppColors.panel,
        surfaceTint: Colors.transparent,
        outline: AppColors.navigationIcon,
        outlineVariant: line,
        inversePrimary: orange,
      ),
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? const Icon(Icons.check_rounded, size: 16)
              : null,
        ),
      ),
      appBarTheme: const AppBarTheme(
        toolbarHeight: 58,
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        systemOverlayStyle: AppColors.systemBars,
        foregroundColor: Colors.white,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.field,
        labelStyle: const TextStyle(color: muted),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.focused)
                ? orange
                : Colors.white70,
            fontWeight: FontWeight.w500,
          ),
        ),
        border: _outline(line),
        enabledBorder: _outline(const Color(0xFF404044)),
        focusedBorder: _outline(orange),
        errorBorder: _outline(red),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: AppColors.field,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(9)),
        ),
        side: BorderSide(color: Color(0x44FFFFFF)),
        selectedColor: Color(0xFF412315),
        labelStyle: TextStyle(color: Colors.white),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: line),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: line),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: orange,
        foregroundColor: Colors.black,
        shape: StadiumBorder(),
      ),
      dividerColor: line,
      dividerTheme: const DividerThemeData(color: line, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
          side: BorderSide(color: line),
        ),
        backgroundColor: AppColors.panel,
        contentTextStyle: TextStyle(color: Colors.white),
      ),
    ),
    home: store.error == null ? const SplashScreen() : const _RecoveryScreen(),
  );
}

class _RecoveryScreen extends StatefulWidget {
  const _RecoveryScreen();
  @override
  State<_RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<_RecoveryScreen> {
  bool busy = false;

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
      if (!mounted || store.error != null) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => store.profile == null
              ? const AccessScreen()
              : const NavigationShell(),
        ),
      );
    } catch (_) {
      hint('Не удалось сменить профиль. Попробуйте ещё раз.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = store.backupOwner;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (owner != null) ...[
                  title(owner.login ?? 'Гостевой дневник'),
                  gap(),
                ],
                Text(store.error ?? ''),
                gap(20),
                action(
                  'Повторить',
                  busy ? null : () => run(store.open),
                  accent: true,
                ),
                if (owner != null) ...[
                  gap(),
                  action(
                    'Восстановить из копии',
                    busy ? null : () => run(() => restoreDiary(context)),
                  ),
                  gap(),
                  action(
                    'Вернуть предыдущий дневник',
                    busy
                        ? null
                        : () =>
                              run(() => restoreDiary(context, previous: true)),
                  ),
                  gap(),
                  action(
                    'Выбрать другой профиль',
                    busy ? null : () => run(store.signOut),
                  ),
                  gap(),
                  label('При выходе дневник останется на телефоне.'),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

OutlineInputBorder _outline(Color stroke) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(10),
  borderSide: BorderSide(color: stroke),
);
