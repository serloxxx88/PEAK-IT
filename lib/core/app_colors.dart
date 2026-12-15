import 'package:flutter/material.dart';

abstract final class AppColors {
  static const background = Color(0xFF000000);
  static const navigationBackground = Color(0xFF0F1014);
  static const navigationIcon = Color(0xFFC1C1C5);
  static const activeNavigationIcon = Colors.white;
  static const field = Color(0xFF17181D);
  static const panel = Color(0xFF202126);
  static const caption = Color(0xFFB6B6BA);
  static const metric = Color(0xFFACACB0);
  static const accent = Color(0xFFFF600E);
  static const silver = Color(0xFFDDDDDD);
  static const green = Color(0xFF47E36E);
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
