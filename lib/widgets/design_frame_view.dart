import 'package:flutter/material.dart';

import '../core/app_colors.dart';

class DesignFrameView extends StatelessWidget {
  const DesignFrameView({
    required this.assetPath,
    required this.designHeight,
    required this.visibleDesignHeight,
    this.scrollable = false,
    super.key,
  });

  static const _designWidth = 804.0;

  final String assetPath;
  final double designHeight;
  final double visibleDesignHeight;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = constraints.maxWidth / _designWidth;
        final imageHeight = designHeight * scale;
        final contentHeight = visibleDesignHeight * scale;
        final footerHeight = (designHeight - visibleDesignHeight) * scale;
        final frame = ClipRect(
          child: SizedBox(
            width: constraints.maxWidth,
            height: contentHeight,
            child: OverflowBox(
              alignment: Alignment.topCenter,
              minWidth: constraints.maxWidth,
              maxWidth: constraints.maxWidth,
              minHeight: imageHeight,
              maxHeight: imageHeight,
              child: Image.asset(
                assetPath,
                width: constraints.maxWidth,
                height: imageHeight,
                fit: BoxFit.fill,
              ),
            ),
          ),
        );
        final page = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            frame,
            SizedBox(
              width: constraints.maxWidth,
              height: footerHeight,
              child: const ColoredBox(color: AppColors.navigationBackground),
            ),
          ],
        );

        if (!scrollable) {
          return SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: page,
          );
        }

        return SingleChildScrollView(
          key: const ValueKey('statistics-scroll-view'),
          child: page,
        );
      },
    );
  }
}
