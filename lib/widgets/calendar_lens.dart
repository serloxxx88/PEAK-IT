import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';

import 'glass.dart';

/// Refract the scrolling grid once in viewport coordinates. The glass rim,
/// month controls and touch targets stay in their original positions.
class CalendarLens extends StatefulWidget {
  const CalendarLens({super.key, required this.child});
  final Widget child;

  @override
  State<CalendarLens> createState() => _CalendarLensState();
}

class _CalendarLensState extends State<CalendarLens> {
  static final _program = ui.FragmentProgram.fromAsset(
    'shaders/calendar_lens.frag',
  );
  ui.FragmentShader? _shader;
  ui.ImageFilter? _filter;

  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported) _load();
  }

  Future<void> _load() async {
    try {
      final program = await _program;
      if (!mounted) return;
      final shader = _shader = program.fragmentShader();
      final filter = ui.ImageFilter.shader(shader);
      setState(() => _filter = filter);
    } catch (error) {
      debugPrint('Calendar lens unavailable: $error');
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ui.ImageFilter.isShaderFilterSupported) return widget.child;
    // Keep the PageView mounted while the shader loads or settings change.
    return ImageFiltered(
      enabled:
          _filter != null &&
          !MediaQuery.highContrastOf(context) &&
          GlassStyle.of(context).transparency > 0,
      imageFilter: _filter ?? ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0),
      child: widget.child,
    );
  }
}
