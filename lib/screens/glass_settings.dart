import '../ui.dart';
import '../widgets/app_surface.dart';
import '../widgets/liquid_dock.dart';

class BackgroundSettings extends StatefulWidget {
  const BackgroundSettings({super.key});

  @override
  State<BackgroundSettings> createState() => _BackgroundSettingsState();
}

class _BackgroundSettingsState extends State<BackgroundSettings> {
  AppBackground draft = diary.background;

  Widget option(AppBackground value) {
    final selected = draft == value;
    return Expanded(
      child: Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        button: true,
        child: contentPanel(
          key: ValueKey('background-${value.name}'),
          radius: 18,
          raised: selected,
          onTap: () => setState(() => draft = value),
          child: Container(
            foregroundDecoration: BoxDecoration(
              border: selected ? Border.all(color: orange, width: 2) : null,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: .8,
                  child: ColoredBox(
                    color: AppColors.background,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (value == AppBackground.mountain)
                          const Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              heightFactor: .68,
                              widthFactor: 1,
                              child: MountainScene(),
                            ),
                          ),
                        Align(
                          alignment: const Alignment(0, -.62),
                          child: ExcludeSemantics(child: logo(width: 84)),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: label(
                          value.title,
                          size: 16,
                          bold: true,
                          color: Colors.white,
                        ),
                      ),
                      gap(6),
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: selected ? orange : muted,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _AppearanceEditor(
    title: 'Фон',
    background: draft,
    onSave: draft == diary.background
        ? null
        : (journal) => journal.background = draft,
    controls: [
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              option(AppBackground.black),
              gap(),
              option(AppBackground.mountain),
            ],
          ),
        ),
      ),
    ],
  );
}

class GlassSettings extends StatefulWidget {
  const GlassSettings({super.key});

  @override
  State<GlassSettings> createState() => _GlassSettingsState();
}

class _GlassSettingsState extends State<GlassSettings> {
  GlassPreferences draft = diary.glass;

  Widget control(String name, int value, ValueChanged<int> update) {
    void change(int v) {
      if (v != value) setState(() => update(v));
    }

    return Semantics(
      container: true,
      slider: true,
      enabled: true,
      excludeSemantics: true,
      label: name,
      value: '$value %',
      increasedValue: value < 100 ? '${value + 1} %' : null,
      decreasedValue: value > 0 ? '${value - 1} %' : null,
      onIncrease: value < 100 ? () => change(value + 1) : null,
      onDecrease: value > 0 ? () => change(value - 1) : null,
      child: Column(
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 6,
              runSpacing: Space.inset,
              children: [
                label(name, size: 16, color: AppColors.text),
                label('$value %', size: 16, bold: true, color: AppColors.text),
              ],
            ),
          ),
          SizedBox(
            height: kMinInteractiveDimension,
            child: Slider(
              key: ValueKey(name),
              max: 100,
              value: value.toDouble(),
              onChanged: (v) => change(v.round()),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    final compact = MediaQuery.sizeOf(context).height < 840;
    final (:brightness, :transparency, :blur) = draft;
    return _AppearanceEditor(
      title: 'Liquid Glass',
      background: AppBackground.black,
      glass: draft,
      onSave: draft == diary.glass ? null : (journal) => journal.glass = draft,
      controls: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            trackHeight: 6,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
            inactiveTrackColor: const Color(0xFF3B3B40),
            thumbColor: Colors.white,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12),
            overlayColor: const Color(0x22FFFFFF),
          ),
          child: box(
            Column(
              children: [
                control(
                  'Яркость',
                  brightness,
                  (v) => draft = (
                    brightness: v,
                    transparency: transparency,
                    blur: blur,
                  ),
                ),
                gap(compact ? 4 : 12),
                control(
                  'Прозрачность',
                  transparency,
                  (v) => draft = (
                    brightness: brightness,
                    transparency: v,
                    blur: blur,
                  ),
                ),
                gap(compact ? 4 : 12),
                control(
                  'Размытие',
                  blur,
                  (v) => draft = (
                    brightness: brightness,
                    transparency: transparency,
                    blur: v,
                  ),
                ),
              ],
            ),
          ),
        ),
        gap(compact ? 14 : 20),
        label(
          contrast
              ? 'Включена высокая контрастность. Эффекты станут видны после её отключения.'
              : 'Прозрачность меняет плотность стекла. При размытии 0 % фон остаётся резким.',
          size: 14,
        ),
        gap(compact ? 10 : 24),
        TextButton.icon(
          style: TextButton.styleFrom(
            disabledForegroundColor: muted,
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          onPressed: draft == defaultGlass
              ? null
              : () => setState(() => draft = defaultGlass),
          icon: const Icon(Icons.refresh_rounded, size: 19),
          label: const Text('По умолчанию'),
        ),
      ],
    );
  }
}

/// Both editors keep a local draft. Only Liquid Glass previews the dock.
class _AppearanceEditor extends StatefulWidget {
  const _AppearanceEditor({
    required this.title,
    required this.background,
    this.glass,
    required this.onSave,
    required this.controls,
  });

  final String title;
  final AppBackground background;
  final GlassPreferences? glass;
  final void Function(Journal)? onSave;
  final List<Widget> controls;

  @override
  State<_AppearanceEditor> createState() => _AppearanceEditorState();
}

class _AppearanceEditorState extends State<_AppearanceEditor> {
  bool saving = false;

  Future<void> save() async {
    if (saving) return;
    final apply = widget.onSave;
    if (apply == null) {
      close(context);
      return;
    }
    if (store.saving) {
      hint('Дождитесь окончания записи и повторите сохранение.');
      return;
    }
    setState(() => saving = true);
    final ok = await store.change(apply);
    if (!mounted) return;
    if (ok) {
      close(context);
    } else {
      setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final compact = MediaQuery.sizeOf(context).height < 840;
    return PopScope(
      canPop: !saving,
      child: PeakScaffold(
        previewBackground: widget.background,
        appBar: AppBar(
          title: FittedBox(fit: BoxFit.scaleDown, child: Text(widget.title)),
          actions: [
            TextButton(
              onPressed: saving ? null : save,
              child: const Text('Готово', style: TextStyle(fontSize: 16)),
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: AbsorbPointer(
            absorbing: saving,
            child: ListView(
              padding: widget.glass == null
                  ? EdgeInsets.only(
                      top: Space.section,
                      bottom: bottom + Space.section,
                    )
                  : EdgeInsets.only(bottom: bottom + 18),
              children: [
                if (widget.glass case final glass?) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      Space.top,
                      20,
                      Space.small,
                    ),
                    child: title('Предпросмотр'),
                  ),
                  SizedBox(
                    height:
                        (compact ? 264 : 286) +
                        LiquidDock.extent(context) -
                        LiquidDock.height,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        const MountainScene(),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.transparent,
                                AppColors.background,
                              ],
                              stops: [.82, 1],
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.only(bottom: compact ? 14 : 18),
                          child: MediaQuery.removePadding(
                            context: context,
                            removeBottom: true,
                            child: GlassStyle(
                              values: glass,
                              child: const _GlassPreview(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                for (final child in widget.controls)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.page),
                    child: child,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep the same bottom inset, width and rendering path as the real dock.
class _GlassPreview extends StatefulWidget {
  const _GlassPreview();
  @override
  State<_GlassPreview> createState() => _GlassPreviewState();
}

class _GlassPreviewState extends State<_GlassPreview> {
  final page = PageController(initialPage: 1);
  final query = TextEditingController();

  @override
  void dispose() {
    page.dispose();
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            left: 14,
            right: 14,
            bottom: MediaQuery.paddingOf(context).bottom + 8,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 465),
                child: LiquidDock(
                  currentIndex: 1,
                  preview: true,
                  controller: page,
                  onSelected: (_) {},
                  compact: false,
                  onSearch: () {},
                  searching: false,
                  query: query,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
