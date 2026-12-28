import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../core/app_colors.dart';
import '../domain/journal.dart';
import '../store.dart';
import 'glass.dart';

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
        color: AppColors.background,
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
              backgroundColor: Colors.transparent,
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
    this.shortFade = false,
    this.hasBottomActions = false,
    this.preview,
  });

  final Widget child;
  final bool rounded, hasBottomActions, shortFade;
  final double? dockInset;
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
        color: mountain ? Colors.transparent : AppColors.background,
        clipBehavior: rounded ? Clip.antiAlias : Clip.none,
        borderRadius: rounded
            ? const BorderRadius.vertical(top: Radius.circular(15))
            : null,
        child: inset == null
            ? content
            : Stack(
                fit: StackFit.expand,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: inset),
                    curve: const Cubic(.32, .08, .28, 1),
                    duration:
                        hasBottomActions ||
                            MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 380),
                    builder: (_, extent, page) => ScrollEdge(
                      inset: extent,
                      shortFade: shortFade,
                      background: mountain ? null : AppColors.background,
                      child: page!,
                    ),
                    child: content,
                  ),
                  // Keep lettering out of the system strip without cutting off
                  // the background visible through the floating controls.
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    height: MediaQuery.viewPaddingOf(context).bottom + 20,
                    child: const IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              AppColors.background,
                              AppColors.background,
                            ],
                            stops: [0, .6, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      );
    },
  );
}

/// Keep a full-height viewport, with the last rows scrollable above the controls.
/// The panel inset controls the soft focus and touch boundary only.
class ScrollEdge extends SingleChildRenderObjectWidget {
  const ScrollEdge({
    super.key,
    required this.inset,
    required super.child,
    this.background,
    this.shortFade = false,
  });
  final double inset;
  final Color? background;
  final bool shortFade;

  _EdgeStyle _style(BuildContext context) {
    final glass = GlassStyle.of(context);
    final opaque =
        MediaQuery.highContrastOf(context) || glass.transparency == 0;
    final diffusion = opaque ? 0.0 : glass.blur / defaultGlass.blur;
    return (
      inset: inset,
      base: background,
      opaque: opaque,
      // Only the list fades under the controls. The wallpaper is a separate layer.
      fade: (1 - diffusion).clamp(0.0, 1.0),
      lead: shortFade ? 14.0 : 18.0,
      ratio: MediaQuery.devicePixelRatioOf(context),
      blur: 2.6 * diffusion,
      curl:
          !MediaQuery.disableAnimationsOf(context) &&
          View.of(context).viewInsets.bottom == 0,
    );
  }

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderScrollEdge(_style(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderScrollEdge).style = _style(context);
  }
}

typedef _EdgeStyle = ({
  double inset,
  Color? base,
  bool opaque,
  double fade,
  double lead,
  double ratio,
  double blur,
  bool curl,
});

/// Switching the wallpaper must not unmount the PageView or lose scroll state.
class _RenderScrollEdge extends RenderProxyBox {
  _RenderScrollEdge(this._style) {
    if (ui.ImageFilter.isShaderFilterSupported) {
      _program.then((program) {
        _effect = program;
        if (attached) markNeedsPaint();
      });
    }
  }

  static final _program = _loadProgram();
  static Future<ui.FragmentProgram?> _loadProgram() async {
    try {
      return await ui.FragmentProgram.fromAsset('shaders/scroll_edge.frag');
    } catch (error) {
      debugPrint('Scroll edge shader unavailable: $error');
      return null;
    }
  }

  ui.FragmentProgram? _effect;
  ui.FragmentShader? _shader;
  _EdgeStyle _style;
  double get _edge => size.height - _style.inset;

  set style(_EdgeStyle value) {
    if (_style == value) return;
    if (_style.inset != value.inset) markNeedsSemanticsUpdate();
    _style = value;
    final previous = _shader;
    _shader = null;
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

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
    final program = _effect;
    if (program != null && !_style.opaque) {
      final filter = layer is ImageFilterLayer
          ? layer! as ImageFilterLayer
          : ImageFilterLayer();
      if (_shader == null || filter.imageFilter == null) {
        final ratio = _style.ratio;
        final shader = _shader ??= program.fragmentShader();
        // Flutter supplies texture dimensions in floats 0 and 1.
        shader
          ..setFloat(2, _style.inset * ratio)
          ..setFloat(3, _style.lead * ratio)
          ..setFloat(4, _style.blur * ratio)
          ..setFloat(5, _style.curl ? 46.0 * ratio : 0)
          ..setFloat(6, _style.fade);
        filter.imageFilter = ui.ImageFilter.shader(shader);
      }
      layer = filter;
      context.pushLayer(filter, (context, offset) {
        // Bound the input to the whole viewport. Without this clear, Impeller
        // can crop the texture to the last painted row as the list moves.
        context.canvas.drawRect(
          offset & size,
          Paint()..blendMode = BlendMode.clear,
        );
        super.paint(context, offset);
      }, offset);
      return;
    }

    // Keep silhouettes visible on renderers without runtime image filters.
    final band = Rect.fromLTRB(0, _edge - _style.lead, size.width, size.height);
    final maskContent = _style.base == null;
    final ink = _style.base ?? Colors.white;
    final edge = _style.lead / band.height;
    final rim = (1 - 10.0 / band.height).clamp(edge, 1.0);
    final ramp = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        for (final a in [
          0.0,
          .18 + .54 * _style.fade,
          .28 + .54 * _style.fade,
          1.0,
        ])
          ink.withValues(alpha: maskContent ? 1 - a : a),
      ],
      stops: [0, edge, rim, 1],
    );
    if (maskContent) {
      final mask = layer is ShaderMaskLayer
          ? layer! as ShaderMaskLayer
          : ShaderMaskLayer();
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
              colors: [
                AppColors.background,
                Color(0xAA090A0D),
                Colors.transparent,
                Color(0x30000000),
              ],
              stops: [0, .52, .78, 1],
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
                    ? const [AppColors.background, Colors.black87]
                    : hasDock
                    ? [AppColors.background.withAlpha(0x4D), Colors.transparent]
                    : [
                        AppColors.background.withAlpha(0x70),
                        const Color(0xA0000000),
                      ],
              ),
            ),
          ),
      ],
    ),
  );
}
