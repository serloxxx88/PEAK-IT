import 'package:flutter/material.dart';

abstract final class AppColors {
  static const background = Color(0xFF060608);
  static const navigationBackground = Color(0xFF0F1014);
  static const navigationIcon = Color(0xFF66676B);
  static const activeNavigationIcon = Colors.white;
  static const field = Color(0xFF17181D);
  static const panel = Color(0xFF202126);
  static const caption = Color(0xFFA7A7A8);
  static const metric = Color(0xFF8C8C8C);
  static const accent = Color(0xFFFF5500);
  static const silver = Color(0xFFDDDDDD);
  static const green = Color(0xFF47E36E);
  static const yellow = Color(0xFFFFCD25);
  static const orange = Color(0xFFFF6C20);
  static const red = Color(0xFFE80128);

  static const card = RadialGradient(
    center: Alignment.topLeft,
    radius: 1,
    transform: _CardTransform(),
    colors: [Color(0xFF1B1C20), panel, panel],
    stops: [0, .51054853, .85167891],
  );
  static const heading = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x82E5E5E5), Colors.white, Color(0x7AFFFFFF)],
    stops: [0, .53586495, 1],
  );
  static const weekday = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0x00E5E5E5), caption, Color(0x00FFFFFF)],
    stops: [0, .53164554, 1],
  );
  static const secondaryText = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF2F2F2F), Color(0xFFA0A0A0), Color(0xFF3D3D3D)],
    stops: [0, .50210971, 1],
  );
  static const recordTitle = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF808080), Color(0xFFE6E6E6), Color(0xFF808080)],
    stops: [0, .50210971, 1],
  );
  static const value = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFCCCCCC), Colors.white, Color(0xFFCCCCCC)],
    stops: [.00421941, .50210971, 1],
  );
}

// Pixso 7:519 / 47:172. Map the exported SVG ellipse to the actual card bounds.
class _CardTransform extends GradientTransform {
  const _CardTransform();

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final x = bounds.width / 353.403625;
    final y = bounds.height / 96.204826;
    final r = bounds.shortestSide;
    return Matrix4.identity()
      ..setEntry(0, 0, -61.5325 * x / r)
      ..setEntry(1, 0, -120.329 * y / r)
      ..setEntry(0, 1, 123.225 * x / r)
      ..setEntry(1, 1, -63.0137 * y / r)
      ..setTranslationRaw(
        bounds.left + 271.8438 * x,
        bounds.top + 40.1701 * y,
        0,
      )
      ..translateByDouble(-bounds.left, -bounds.top, 0, 1);
  }
}
