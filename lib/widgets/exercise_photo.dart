import '../ui.dart';

/// Decode only the pixels needed in a list. The gallery reads the full JPEG.
class ExercisePhoto extends StatelessWidget {
  const ExercisePhoto(this.exercise, {super.key, this.size = 50});
  final Exercise exercise;
  final double size;

  @override
  Widget build(BuildContext context) {
    final path = exercise.images.firstOrNull;
    final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    final fallback = Icon(
      Icons.fitness_center_rounded,
      color: muted,
      size: size * .5,
    );
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.card,
      ),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x99D7D7DC), width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: path == null
          ? fallback
          : Image.asset(
              path,
              cacheWidth: pixels,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}

class ExerciseHero extends StatefulWidget {
  const ExerciseHero(this.exercise, {super.key});
  final Exercise exercise;
  @override
  State<ExerciseHero> createState() => _ExerciseHeroState();
}

class _ExerciseHeroState extends State<ExerciseHero> {
  final pages = PageController(keepPage: false);
  int phase = 0;
  @override
  void didUpdateWidget(ExerciseHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.exercise.id != oldWidget.exercise.id) {
      phase = 0;
      if (pages.hasClients) pages.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercise;
    final images = exercise.images;
    final height = MediaQuery.sizeOf(context).height < 820 ? 216.0 : 244.0;
    void go(int index) {
      if (pages.hasClients) pages.jumpToPage(index);
    }

    Future<void> zoom() async {
      var selected = phase;
      final route = MaterialPageRoute<void>(
        builder: (_) =>
            _Gallery(exercise, phase, onChanged: (value) => selected = value),
      );
      await Navigator.push(context, route);
      await route.completed;
      if (mounted && widget.exercise.id == exercise.id && selected != phase) {
        go(selected);
      }
    }

    return box(
      SizedBox(
        height: height,
        child: images.isEmpty
            ? const Center(
                child: Icon(
                  Icons.fitness_center_rounded,
                  size: 62,
                  color: muted,
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    onTap: zoom,
                    child: PageView.builder(
                      controller: pages,
                      itemCount: images.length,
                      onPageChanged: (i) => setState(() => phase = i),
                      itemBuilder: (_, i) => Image.asset(
                        images[i],
                        fit: BoxFit.contain,
                        semanticLabel: exercise.name,
                        cacheHeight:
                            (height * MediaQuery.devicePixelRatioOf(context))
                                .round(),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 10,
                    left: 8,
                    right: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (images.length > 1)
                          Flexible(
                            child: box(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Предыдущая фаза',
                                    onPressed: phase == 0
                                        ? null
                                        : () => go(phase - 1),
                                    icon: const Icon(Icons.chevron_left),
                                  ),
                                  Flexible(
                                    child: Semantics(
                                      liveRegion: true,
                                      child: Text(
                                        '${phase + 1} из ${images.length}',
                                        semanticsLabel:
                                            'Фаза ${phase + 1} из ${images.length}',
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Следующая фаза',
                                    onPressed: phase + 1 == images.length
                                        ? null
                                        : () => go(phase + 1),
                                    icon: const Icon(Icons.chevron_right),
                                  ),
                                ],
                              ),
                              padding: 0,
                            ),
                          ),
                        gap(Space.small),
                        IconButton.filledTonal(
                          tooltip: 'Увеличить изображение',
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(48),
                            side: const BorderSide(color: Colors.white38),
                            backgroundColor: AppColors.card,
                          ),
                          icon: const Icon(Icons.fullscreen),
                          onPressed: zoom,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      padding: 0,
      color: AppColors.ink,
    );
  }
}

class ExercisePictures extends StatelessWidget {
  const ExercisePictures(this.exercise, {super.key});
  final Exercise exercise;

  @override
  Widget build(BuildContext context) {
    final pictures = exercise.images;
    if (pictures.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = ((box.maxWidth - 20) / pictures.length).clamp(
            48.0,
            100.0,
          );
          return Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final (i, path) in pictures.indexed)
                Semantics(
                  button: true,
                  label: 'Увеличить изображение ${i + 1} из ${pictures.length}',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => push(context, _Gallery(exercise, i)),
                    child: Container(
                      width: size,
                      height: size,
                      clipBehavior: Clip.antiAlias,
                      decoration: const BoxDecoration(shape: BoxShape.circle),
                      foregroundDecoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white38),
                      ),
                      child: Image.asset(
                        path,
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                        cacheWidth:
                            (size * MediaQuery.devicePixelRatioOf(context))
                                .ceil(),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Gallery extends StatefulWidget {
  const _Gallery(this.exercise, this.index, {this.onChanged});
  final ValueChanged<int>? onChanged;
  final Exercise exercise;
  final int index;
  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  late final _pages = PageController(initialPage: widget.index);
  late int _index = widget.index;
  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.exercise.images;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (images.length > 1) ...[
            IconButton(
              tooltip: 'Предыдущая фаза',
              onPressed: _index == 0
                  ? null
                  : () => _pages.jumpToPage(_index - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            IconButton(
              tooltip: 'Следующая фаза',
              onPressed: _index + 1 == images.length
                  ? null
                  : () => _pages.jumpToPage(_index + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ],
        title: Text(
          images.length == 1
              ? 'Упражнение'
              : '${_index + 1} / ${images.length}',
          semanticsLabel: images.length == 1
              ? null
              : 'Фаза ${_index + 1} из ${images.length}',
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pages,
                onPageChanged: (i) {
                  setState(() => _index = i);
                  widget.onChanged?.call(i);
                },
                itemCount: images.length,
                itemBuilder: (_, i) => InteractiveViewer(
                  maxScale: 4,
                  child: Image.asset(
                    images[i],
                    fit: BoxFit.contain,
                    semanticLabel:
                        '${widget.exercise.name}, изображение ${i + 1}',
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Text(
                widget.exercise.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
