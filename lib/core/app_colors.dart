import 'package:flutter/material.dart';

abstract final class AppColors {
  static const home = Color(0xFF090A0D);
  static const text = Color(0xFFF7F7FA);
  static const graphite = [Color(0xFF19191B), Color(0xFF131315)];
  static const elevated = [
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

  static const background = Color(0xFF000000);
  static const navigationBackground = Color(0xFF101014);
  static const navigationIcon = Color(0xFFC1C1C5);
  static const activeNavigationIcon = Colors.white;
  static const field = Color(0xFF17181D);
  static const panel = Color(0xFF202126);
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
