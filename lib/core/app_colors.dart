import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class AppColors {
  // The same canvas continues through headers, system insets and scroll edges.
  static const background = Color(0xFF090A0D);
  static const card = Color(0xFF191A1F);
  static const field = Color(0xFF17181D);
  static const cardDivider = Color(0x15FFFFFF);
  static const cardOutline = Color(0x42CCCCD5);
  static const panel = Color(0xFF202126);
  static const systemBars = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  static const text = Color(0xFFF7F7FA);
  static const planWorkout = Color(0xFF63F0BB);
  static const freeWorkout = Color(0xFFA48AFF);
  static const calendarTodayText = Color(0xFF0D0E11);
  static const calendarToday = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFF9F5D), Color(0xFFFF812F), Color(0xFFFF640E)],
    stops: [0, .35, 1],
  );
  static const softLight = LinearGradient(
    begin: Alignment(-.85, -1.7),
    end: Alignment(.65, .94),
    colors: [Color(0xFF383A42), Color(0xFF282930), Color(0xFF1F2026)],
    stops: [0, .48, 1],
  );
  static const calendarGradient = [Color(0xFF1E1F24), Color(0xFF17181B)];
  static const ratingGradient = [
    Color(0xFF24252A),
    Color(0xFF1D1D23),
    Color(0xFF19191E),
  ];
  static const amber = [
    Color(0xFFFFA15E),
    Color(0xFFFF883A),
    Color(0xFFFF7C27),
    Color(0xFFFF691A),
  ];
  static const ink = Color(0xFF16110E);

  static const navigationIcon = Color(0xFFC1C1C5);
  static const activeNavigationIcon = Colors.white;
  static const caption = Color(0xFFCBCBD0);
  static const metric = Color(0xFFACACB0);
  static const accent = Color(0xFFFF883A);
  static const silver = Color(0xFFDDDDDD);
  static const green = Color(0xFF48E487);
  static const yellow = Color(0xFFFFCD25);
  static const orange = Color(0xFFFF6C20);
  static const red = Color(0xFFE80128);

  static const value = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFCCCCCC), Colors.white, Color(0xFFCCCCCC)],
    stops: [.00421941, .50210971, 1],
  );
}
