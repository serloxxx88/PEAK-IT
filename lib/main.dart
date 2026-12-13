import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/splash_screen.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await store.open();
  runApp(PeakItApp(key: UniqueKey()));
}

class PeakItApp extends StatelessWidget {
  const PeakItApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PEAK-IT',
    debugShowCheckedModeBanner: false,
    scaffoldMessengerKey: messages,
    locale: const Locale('ru'),
    supportedLocales: const [Locale('ru')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.black,
      colorScheme: const ColorScheme.dark(
        primary: orange,
        onPrimary: Colors.black,
        primaryContainer: orange,
        onPrimaryContainer: Colors.black,
        secondary: green,
        onSecondary: Colors.black,
        secondaryContainer: line,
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
        surfaceContainerHighest: line,
        surfaceTint: Colors.transparent,
        outline: AppColors.navigationIcon,
        outlineVariant: line,
        inversePrimary: orange,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        titleTextStyle: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.field,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
      dividerColor: line,
      dividerTheme: const DividerThemeData(color: line, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: line,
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
