import '../ui.dart';
import '../widgets/liquid_dock.dart';

class GlassSettings extends StatefulWidget {
  const GlassSettings({super.key});

  @override
  State<GlassSettings> createState() => _GlassSettingsState();
}

class _GlassSettingsState extends State<GlassSettings> {
  GlassPreferences draft = diary.glass;
  bool saving = false;

  Future<void> save() async {
    if (saving) return;
    if (draft == diary.glass) {
      close(context);
      return;
    }
    if (store.saving) {
      hint('Дождитесь окончания записи и повторите сохранение.');
      return;
    }
    setState(() => saving = true);
    final ok = await store.change((journal) => journal.glass = draft);
    if (!mounted) return;
    if (ok) {
      close(context);
    } else {
      setState(() => saving = false);
    }
  }

  Widget control(String name, int value, ValueChanged<int> update) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
          ),
          Text(
            '$value %',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
      Semantics(
        label: name,
        child: Slider(
          key: ValueKey(name),
          max: 100,
          value: value.toDouble(),
          semanticFormatterCallback: (v) => '${v.round()} %',
          onChanged: saving
              ? null
              : (v) {
                  if (v.round() != value) setState(() => update(v.round()));
                },
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final contrast = MediaQuery.highContrastOf(context);
    final (:brightness, :transparency, :blur) = draft;
    return PopScope(
      canPop: !saving,
      child: PeakScaffold(
        appBar: AppBar(
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Liquid Glass'),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : save,
              child: const Text('Готово'),
            ),
          ],
        ),
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, bounds) {
              final bottom = MediaQuery.paddingOf(context).bottom;
              final previewHeight =
                  (bounds.maxHeight * .42).clamp(170.0, 390.0) + bottom;
              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(18, 24, 18, 8),
                      children: [
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 5,
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 24,
                            ),
                            inactiveTrackColor: const Color(0xFF3B3B40),
                            thumbColor: Colors.white,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 10,
                            ),
                            overlayColor: const Color(0x22FFFFFF),
                          ),
                          child: GlassPanel(
                            radius: 20,
                            padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                            child: Column(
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
                                gap(10),
                                control(
                                  'Прозрачность',
                                  transparency,
                                  (v) => draft = (
                                    brightness: brightness,
                                    transparency: v,
                                    blur: blur,
                                  ),
                                ),
                                gap(10),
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
                        gap(8),
                        TextButton.icon(
                          onPressed: saving || draft == defaultGlass
                              ? null
                              : () => setState(() => draft = defaultGlass),
                          icon: const Icon(Icons.refresh_rounded, size: 19),
                          label: const Text('По умолчанию'),
                        ),
                        gap(8),
                        label(
                          contrast
                              ? 'Включена высокая контрастность. Эффекты станут видны после её отключения.'
                              : 'Размытие действует на нижнюю панель и всплывающие окна. Установите 0 %, чтобы отключить фильтр.',
                          size: 14,
                          align: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: previewHeight,
                    child: GlassStyle(
                      values: draft,
                      child: const _GlassPreview(),
                    ),
                  ),
                ],
              );
            },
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
  final page = PageController();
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
          RepaintBoundary(
            child: Image.asset(
              'design/assets/alpenglow.png',
              fit: BoxFit.cover,
              alignment: const Alignment(0, -.77),
              cacheWidth:
                  (MediaQuery.sizeOf(context).width *
                          MediaQuery.devicePixelRatioOf(context))
                      .round(),
            ),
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
          Positioned(
            left: 14,
            right: 14,
            bottom: MediaQuery.paddingOf(context).bottom + 9,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 465),
                child: LiquidDock(
                  currentIndex: 1,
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
