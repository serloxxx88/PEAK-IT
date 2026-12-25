import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
              extendBody: bottomNavigationBar != null,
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

/// The wallpaper stays outside the scrolling content and its edge effect.
class AppSurface extends StatelessWidget {
  const AppSurface({
    super.key,
    required this.child,
    this.rounded = false,
    this.dockInset,
    this.hasBottomActions = false,
    this.base = AppColors.background,
    this.preview,
  });

  final Widget child;
  final bool rounded, hasBottomActions;
  final double? dockInset;
  final Color base;
  final AppBackground? preview;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    child: child,
    builder: (context, content) {
      final mountain =
          (preview ?? store.data.background) == AppBackground.mountain;
      final inset = hasBottomActions
          ? MediaQuery.paddingOf(context).bottom
          : dockInset;
      return Material(
        color: mountain ? Colors.transparent : base,
        clipBehavior: rounded ? Clip.antiAlias : Clip.none,
        borderRadius: rounded
            ? const BorderRadius.vertical(top: Radius.circular(15))
            : null,
        child: inset == null
            ? content
            : TweenAnimationBuilder<double>(
                tween: Tween(end: inset),
                curve: const Cubic(.32, .08, .28, 1),
                duration:
                    hasBottomActions || MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 380),
                builder: (_, extent, page) => ScrollEdge(
                  inset: extent,
                  background: mountain ? null : base,
                  child: page!,
                ),
                child: content,
              ),
      );
    },
  );
}

/// Keep a full-height viewport, with the last rows scrollable above the controls.
/// On a solid surface the fade paints only a narrow band. Over a photo mask the
/// content instead, so that the photograph stays visible through the glass.
class ScrollEdge extends SingleChildRenderObjectWidget {
  const ScrollEdge({
    super.key,
    required this.inset,
    required super.child,
    this.background,
  });
  final double inset;
  final Color? background;

  _EdgeStyle _style(BuildContext context) => (
    inset: inset,
    base: background,
    contrast: MediaQuery.highContrastOf(context),
  );

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderScrollEdge(_style(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderScrollEdge).style = _style(context);
  }
}

typedef _EdgeStyle = ({double inset, Color? base, bool contrast});

/// Switching the wallpaper must not unmount the PageView or lose scroll state.
class _RenderScrollEdge extends RenderProxyBox {
  _RenderScrollEdge(this._style);
  _EdgeStyle _style;
  bool get _mask => _style.base == null && _style.inset > 0;
  double get _edge => size.height - _style.inset;

  set style(_EdgeStyle value) {
    if (_style == value) return;
    final wasMasked = _mask;
    _style = value;
    if (_mask != wasMasked) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  bool get alwaysNeedsCompositing => _mask;

  // A tap in the gap between the capsules must not activate a hidden row.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      position.dy < _edge && super.hitTest(result, position: position);

  @override
  Rect describeApproximatePaintClip(RenderObject child) =>
      Rect.fromLTWH(0, 0, size.width, _edge.clamp(0, size.height));

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_style.inset <= 0 || size.isEmpty) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    final above = _style.contrast ? 24.0 : 36.0;
    final below = _style.contrast ? 0.0 : 4.0;
    final band = Rect.fromLTWH(0, _edge - above, size.width, above + below);
    final ink = _style.base ?? Colors.white;
    final ramp = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        for (final a in const [0.0, .07, .39, .80, .98, 1.0])
          ink.withValues(alpha: _mask ? 1 - a : a),
      ],
      stops: const [0, .18, .38, .62, .83, 1],
    );
    if (_mask) {
      final mask = (layer as ShaderMaskLayer?) ?? ShaderMaskLayer();
      mask
        ..shader = ramp.createShader(band)
        ..maskRect = offset & size
        ..blendMode = BlendMode.dstIn;
      layer = mask;
      context.pushLayer(mask, super.paint, offset);
    } else {
      layer = null;
      super.paint(context, offset);
      final area = Rect.fromLTRB(
        0,
        band.top.clamp(0, size.height),
        size.width,
        size.height,
      );
      context.canvas.drawRect(
        area.shift(offset),
        Paint()..shader = ramp.createShader(band.shift(offset)),
      );
    }
  }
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
