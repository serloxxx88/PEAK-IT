import 'package:flutter/material.dart';
import '../core/app_colors.dart';
import '../domain/journal.dart';
import '../store.dart';

/// The wallpaper fills the window behind the Scaffold. Only the foreground
/// follows the Scaffold's keyboard insets.
class WallpaperScaffold extends StatelessWidget {
  const WallpaperScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.preview,
  });

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar, floatingActionButton;
  final AppBackground? preview;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    child: body,
    builder: (context, content) {
      final mountain =
          (preview ?? store.data.background) == AppBackground.mountain;
      final viewPadding = MediaQuery.viewPaddingOf(context);
      final toolbarHeight = appBar == null
          ? 0.0
          : AppBar.preferredHeightFor(context, appBar!.preferredSize);
      return ColoredBox(
        color: AppColors.navigationBackground,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (mountain)
              Positioned.fill(
                top: viewPadding.top + toolbarHeight,
                child: _MountainLayer(
                  bottom: viewPadding.bottom,
                  hasDock: appBar == null,
                  preview: preview != null,
                ),
              ),
            Scaffold(
              backgroundColor: mountain
                  ? Colors.transparent
                  : AppColors.navigationBackground,
              appBar: appBar,
              bottomNavigationBar: bottomNavigationBar,
              floatingActionButton: floatingActionButton,
              body: content,
            ),
          ],
        ),
      );
    },
  );
}

/// Clips foreground content and lets the wallpaper show through when selected.
class AppSurface extends StatelessWidget {
  const AppSurface({
    super.key,
    required this.child,
    this.rounded = false,
    this.dockInset,
    this.preview,
  });

  final Widget child;
  final bool rounded;
  final double? dockInset;
  final AppBackground? preview;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    child: child,
    builder: (context, content) {
      final mountain =
          (preview ?? store.data.background) == AppBackground.mountain;
      return Material(
        color: mountain ? Colors.transparent : AppColors.background,
        clipBehavior: rounded ? Clip.antiAlias : Clip.none,
        borderRadius: rounded
            ? const BorderRadius.vertical(top: Radius.circular(15))
            : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (dockInset != null)
              // Keep text out of the glass even when blur is set to zero.
              // Clipping instead of resizing keeps the calendar still.
              TweenAnimationBuilder<double>(
                tween: Tween(end: mountain ? dockInset : 0.0),
                curve: Curves.easeOutCubic,
                duration: Duration(
                  milliseconds: MediaQuery.disableAnimationsOf(context)
                      ? 0
                      : 380,
                ),
                builder: (_, inset, page) =>
                    ClipRect(clipper: _AboveDock(inset), child: page),
                child: content,
              )
            else
              content!,
          ],
        ),
      );
    },
  );
}

class _AboveDock extends CustomClipper<Rect> {
  const _AboveDock(this.inset);
  final double inset;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(
    0,
    0,
    size.width,
    (size.height - inset).clamp(0, size.height),
  );

  @override
  bool shouldReclip(_AboveDock oldClipper) => oldClipper.inset != inset;
}

class _MountainLayer extends StatelessWidget {
  const _MountainLayer({
    required this.bottom,
    required this.hasDock,
    required this.preview,
  });

  final double bottom;
  final bool hasDock, preview;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ClipRRect(
      borderRadius: hasDock
          ? BorderRadius.zero
          : const BorderRadius.vertical(top: Radius.circular(15)),
      child: ColoredBox(
        color: AppColors.background,
        child: LayoutBuilder(
          builder: (context, bounds) {
            final height = bounds.maxHeight - (hasDock ? kToolbarHeight : 0);
            return Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                key: const ValueKey('mountain-wallpaper'),
                width: double.infinity,
                height: MountainScene.height(height, bottom),
                child: MountainScene(
                  dimmed: !preview || MediaQuery.highContrastOf(context),
                  hasDock: hasDock,
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

/// The same crop is used on the live screen, in both editors and in the tile.
class MountainScene extends StatelessWidget {
  const MountainScene({super.key, this.dimmed = false, this.hasDock = false});

  final bool dimmed, hasDock;

  static double height(double available, double bottom) =>
      (available * .42).clamp(170.0, 390.0) + bottom;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'design/assets/alpenglow.png',
          excludeFromSemantics: true,
          fit: BoxFit.cover,
          alignment: Alignment(0, hasDock ? -.92 : -.77),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black, Colors.transparent, Color(0x30000000)],
              stops: [0, .45, 1],
            ),
          ),
        ),
        if (dimmed)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: MediaQuery.highContrastOf(context)
                    ? const [Colors.black, Colors.black87]
                    : hasDock
                    ? const [Color(0x4D000000), Colors.transparent]
                    : const [Color(0x70000000), Color(0xA0000000)],
              ),
            ),
          ),
      ],
    ),
  );
}
