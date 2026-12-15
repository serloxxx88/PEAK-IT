import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
    title: 'PEAK-IT',
    builder: (_, child) =>
        live(() => GlassStyle(values: diary.glass, child: child!)),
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
        surface: panel,
        onSurface: Colors.white,
        onSurfaceVariant: muted,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: AppColors.navigationBackground,
        surfaceContainer: AppColors.field,
        surfaceContainerHigh: panel,
        surfaceContainerHighest: AppColors.panel,
        surfaceTint: Colors.transparent,
        outline: AppColors.navigationIcon,
        outlineVariant: line,
        inversePrimary: orange,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.navigationBackground,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        foregroundColor: Colors.white,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 19,
          fontWeight: FontWeight.w600,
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
        backgroundColor: AppColors.field,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: line),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.field,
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
    home: store.error == null
        ? const SplashScreen()
        : Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(store.error!),
                    FilledButton(
                      onPressed: main,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            ),
          ),
  );
}

OutlineInputBorder _outline(Color stroke) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(10),
  borderSide: BorderSide(color: stroke),
);
