import 'dart:async';
import '../ui.dart';
import 'plans.dart';

String setText(Exercise e, Entry a) {
  final x = e.kind;
  final load = x == Format.time
      ? ''
      : x == Format.body && a.g == 0
      ? 'Свой вес'
      : '${x == Format.assist
            ? "−"
            : x == Format.body
            ? "+"
            : ""}${diary.weight(a.g)}';
  return '${load.isEmpty ? "" : "$load × "}${x.timed ? "${a.seconds} с" : "${a.reps}"}';
}

String workoutName(Session w) =>
    diary.plans.where((p) => p.id == w.plan).firstOrNull?.name ??
    'Свободная тренировка';

Future<void> start(BuildContext c, int day, {bool planned = false}) async {
  if (store.saving) return;
  if (diary.draft == null) {
    final s = planned ? diary.slot(day) : null;
    if (planned && (s == null || diary.linked(day) != null)) {
      hint('План уже связан с тренировкой');
      return;
    }
    final w = Session(day, [
      if (s != null)
        for (final m in s.moves) m.copy(),
    ], plan: s?.plan.id);
    if (!await store.change((j) {
      require(j.draft == null);
      j.draft = w;
    })) {
      return;
    }
  }
  if (c.mounted) await push(c, const Workout());
}

Widget sessionTile(BuildContext c, Session w) => item(
  workoutName(w),
  () => push(c, Summary(w.id)),
  sub: '${stamp(w.day)}  ·  ${clock(w.seconds(0))}  ·  ${w.work.length} подх.',
  icon: Icons.fitness_center,
);

class History extends StatelessWidget {
  const History({super.key});
  @override
  Widget build(BuildContext context) => live(
    () => page('История', [
      action('Записать за прошлую дату', () async {
        if (diary.draft != null) {
          hint('Сначала завершите текущую тренировку');
          return;
        }
        final d = await pickDay(context, today());
        if (d == null || !context.mounted) return;
        final plan =
            diary.slot(d) != null &&
            diary.linked(d) == null &&
            await confirm(
              context,
              'Связать тренировку с планом? При отмене откроется свободная запись.',
              yes: 'По плану',
            );
        if (context.mounted) start(context, d, planned: plan);
      }, primary: false),
      gap(),
      if (diary.history.isEmpty)
        label('Завершённые тренировки появятся здесь.'),
      for (final w in diary.history.reversed) sessionTile(context, w),
    ]),
  );
}

class Summary extends StatelessWidget {
  final String id;
  const Summary(this.id, {super.key});
  @override
  Widget build(BuildContext context) => live(() {
    final w = diary.history.where((e) => e.id == id).firstOrNull;
    if (w == null) return const SizedBox.shrink();
    final stats = Totals([w]);
    final prs = records(diary.history).where((p) => p.session == w).toList();
    return page('Итоги тренировки', [
      title(workoutName(w)),
      label(stamp(w.day)),
      gap(),
      box(
        Column(
          children: [
            stat('Время', clock(w.seconds(0))),
            stat('Рабочие подходы', '${stats.sets}'),
            stat('Повторения', '${stats.reps}'),
            if (stats.weighted > 0) stat('Объём', diary.weight(stats.volume)),
            if (w.plan != null)
              stat(
                'План',
                diary.stopped(w.day)
                    ? 'Пауза'
                    : diary.passed(w)
                    ? 'Зачтён'
                    : 'Не выполнен',
              ),
          ],
        ),
      ),
      if (w.note.isNotEmpty) ...[gap(), Text(w.note)],
      if (prs.isNotEmpty) ...[
        section('Личные рекорды'),
        for (final p in prs)
          stat(
            '${p.ex.name} · ${p.type}',
            p.unit == 'g' ? diary.weight(p.value) : '${p.value} ${p.unit}',
            color: green,
          ),
      ],
      for (final m in w.moves) ...[
        section(m.ex.name),
        if (m.original != null) label('Замена по плану'),
        if (m.sets.isEmpty) label('Пропущено'),
        for (final (i, a) in m.sets.indexed)
          stat(
            '${i + 1}. ${a.warm
                ? "Разминка"
                : a.control
                ? "Контроль"
                : "Рабочий"}${a.assisted ? " · с помощью" : ""}${a.note.isEmpty ? "" : " · ${a.note}"}',
            setText(m.ex, a),
          ),
      ],
      gap(24),
      action(
        'Редактировать',
        () => push(context, Workout(history: w)),
        primary: false,
      ),
      item(
        'Удалить тренировку',
        () async {
          if (!await confirm(
            context,
            'Удалить запись? Рейтинг, достижения и статистика пересчитаются.',
            yes: 'Удалить',
          )) {
            return;
          }
          if (await store.change(
                (j) => j.history.removeWhere((s) => s.id == id),
              ) &&
              context.mounted) {
            close(context);
          }
        },
        color: red,
        icon: Icons.delete_outline,
      ),
    ]);
  });
}

class Workout extends StatefulWidget {
  final Session? history;
  const Workout({super.key, this.history});
  @override
  State<Workout> createState() => _WorkoutState();
}

class _WorkoutState extends State<Workout> {
  final repeatDelay = Stopwatch();
  late final editing = widget.history?.clone();
  Session get w => editing ?? diary.draft!;
  Timer? ticker;
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && editing == null && diary.draft != null) setState(() {});
    });
  }

  @override
  void dispose() {
    ticker?.cancel();
    scroll.dispose();
    super.dispose();
  }

  Future<bool> modify(void Function() fn) async {
    if (editing != null) {
      setState(fn);
      return true;
    }
    final ok = await store.change((_) {
      fn();
    });
    if (mounted) setState(() {});
    return ok;
  }

  Entry? previous(Move m) {
    if (m.sets.isNotEmpty) return m.sets.last;
    for (final session in diary.history.reversed) {
      if (session.id == w.id || session.day > w.day) continue;
      for (final ex in session.moves.reversed) {
        if (ex.ex.id == m.ex.id && ex.work.isNotEmpty) return ex.work.last;
      }
    }
    return null;
  }

  Future<bool> submit(Move m, Entry a, int? index) => modify(() {
    if (index != null) {
      m.sets[index] = a;
      return;
    }
    m.sets.add(a);
    if (editing == null && diary.auto && !a.warm) {
      w.restLeft = null;
      w.restEnd = nowMs() + diary.rest * 1000;
    }
  });
  Future<void> input(Move m, [int? index]) async {
    final position = w.moves.indexOf(m);
    final e = m.ex, f = e.kind;
    final old = index == null ? previous(m) : m.sets[index];
    final weight = TextEditingController(
      text: old == null || old.g == 0 ? '' : mass(old.g, diary.lb),
    );
    final count = TextEditingController(
      text: old != null
          ? '${f.timed ? old.seconds : old.reps}'
          : m.goal == 0
          ? ''
          : '${m.goal}',
    );
    final note = TextEditingController(text: index == null ? '' : old?.note);
    bool warm = index != null && old!.warm,
        control = index != null && old!.control,
        assisted = index != null && old!.assisted;
    String? error;
    await sheet<void>(
      context,
      e.name,
      (c, update) => [
        label('${e.gear} · ${e.info}'),
        gap(),
        Row(
          children: [
            if (f != Format.time) ...[
              Expanded(
                child: field(
                  weight,
                  '${f == Format.assist
                      ? "Помощь"
                      : f == Format.body
                      ? "Доп. вес"
                      : "Вес"}, ${diary.unit}',
                  number: true,
                  focus: true,
                ),
              ),
              gap(),
            ],
            Expanded(
              child: field(
                count,
                f.timed ? 'Секунды' : 'Повторы',
                number: true,
                focus: f == Format.time,
              ),
            ),
          ],
        ),
        gap(),
        field(note, 'Заметка к подходу'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Разминка'),
          value: warm,
          onChanged: (v) {
            warm = v;
            if (v) control = false;
            update();
          },
        ),
        if (!f.timed && f != Format.assist)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('С помощью или неполный'),
            value: assisted,
            onChanged: (v) {
              assisted = v!;
              if (v) control = false;
              update();
            },
          ),
        if (e.rated && !warm && !assisted)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Контрольный подход'),
            subtitle: const Text('Сопоставим с прошлой проверкой силы'),
            value: control,
            onChanged: (v) {
              control = v!;
              update();
            },
          ),
        if (error != null) label(error!, color: red),
        action(index == null ? 'Записать подход' : 'Сохранить', () async {
          final g = weight.text.isEmpty ? 0 : grams(weight.text, diary.lb);
          final n = int.tryParse(count.text) ?? 0;
          final entry = Entry(
            g: g ?? -1,
            reps: f.timed ? 0 : n,
            seconds: f.timed ? n : 0,
            warm: warm,
            assisted: assisted,
            control: control,
            note: note.text.trim(),
            at: index == null ? null : old!.at,
          );
          if (!entry.valid(f)) {
            error = control
                ? 'Для контроля нужны вес и 1–10 повторов'
                : 'Проверьте вес и положительное целое количество';
            update();
            return;
          }
          if (await submit(w.moves[position], entry, index)) {
            if (c.mounted) close(c);
          } else if (c.mounted) {
            error = 'Сохранение не удалось. Проверьте место и повторите.';
            update();
          }
        }),
        if (index != null)
          TextButton(
            onPressed: () async {
              if (await modify(() => w.moves[position].sets.removeAt(index)) &&
                  c.mounted) {
                close(c);
              }
            },
            child: label('Удалить подход', color: red),
          ),
      ],
    );
  }

  Future<void> add([int? index]) async {
    if (index != null &&
        w.moves[index].sets.isNotEmpty &&
        !await confirm(
          context,
          'Замена удалит подходы этого упражнения. Продолжить?',
        )) {
      return;
    }
    if (!mounted) return;
    final e = await chooseExercise(context);
    if (e == null || !mounted) return;
    await modify(() {
      if (index == null) {
        w.moves.add(Move(e));
      } else {
        final old = w.moves[index];
        w.moves[index] = Move(
          e,
          target: old.target,
          goal: old.ex.kind.timed == e.kind.timed ? old.goal : 0,
          original: old.original ?? old.ex.id,
        );
      }
    });
    if (index == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
      });
    }
  }

  Future<void> finish() async {
    if (w.work.isEmpty) {
      hint('Добавьте хотя бы один рабочий подход');
      return;
    }
    final duration = TextEditingController(
      text: clock(w.seconds(nowMs()).clamp(1, 604799)),
    );
    String? error;
    await sheet<void>(
      context,
      editing == null ? 'Завершить тренировку' : 'Сохранить изменения',
      (c, update) => [
        label('${stamp(w.day)} · ${workingSets(w.work.length)}'),
        if (editing != null && w.plan == null)
          item('Изменить дату', () async {
            final picked = await pickDay(c, w.day);
            if (picked != null && c.mounted) {
              setState(() => w.day = picked);
              update();
            }
          }, icon: Icons.calendar_month_outlined),
        if (w.day != today() || w.seconds(nowMs()) > 14400)
          label('Уточните фактическое время занятия', color: orange),
        gap(),
        field(duration, 'Длительность · чч:мм:сс'),
        if (editing != null)
          label('Рекорды, статистика и рейтинг будут пересчитаны.'),
        if (error != null) label(error!, color: red),
        gap(),
        action('Сохранить', () async {
          final parts = duration.text
              .split(':')
              .map((s) => int.tryParse(s) ?? -1)
              .toList();
          if (parts.length != 3 ||
              parts.any((v) => v < 0) ||
              parts[0] > 167 ||
              parts[1] > 59 ||
              parts[2] > 59 ||
              parts.every((v) => v == 0)) {
            error = 'Пример длительности: 00:45:00';
            update();
            return;
          }
          final sec = parts[0] * 3600 + parts[1] * 60 + parts[2];
          final session = w;
          final ok = await store.change((j) {
            if (editing == null) {
              j.finish(session, sec, nowMs());
            } else {
              session.end = session.start + session.pausedMs + sec * 1000;
              j.history[j.history.indexWhere((x) => x.id == session.id)] =
                  session;
            }
          });
          if (!mounted || !c.mounted) return;
          if (!ok) {
            error = 'Не удалось сохранить тренировку. Повторите попытку.';
            update();
            return;
          }
          close(c);
          if (editing != null) {
            close(context);
          } else {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => Summary(session.id)),
            );
          }
        }),
      ],
    );
  }

  Widget restTimer() {
    final rest =
        w.restLeft ?? (((w.restEnd ?? nowMs()) - nowMs()) / 1000).ceil();
    return Row(
      children: [
        Expanded(
          child: label(
            rest <= 0 ? 'Отдых · ${diary.rest} с' : 'Отдых · ${clock(rest)}',
            color: rest > 0 ? green : muted,
            bold: true,
          ),
        ),
        IconButton(
          tooltip: rest <= 0 ? 'Запустить отдых' : 'Пауза или продолжение',
          onPressed: () => modify(() {
            if (rest > 0 && w.restEnd != null) {
              w.restLeft = rest;
              w.restEnd = null;
            } else {
              w.restEnd = nowMs() + (rest <= 0 ? diary.rest : rest) * 1000;
              w.restLeft = null;
            }
          }),
          icon: Icon(w.restEnd == null ? Icons.play_arrow : Icons.pause),
        ),
        TextButton(
          onPressed: () => modify(() {
            if (w.restLeft != null) {
              w.restLeft = rest + 15;
            } else {
              w.restEnd = nowMs() + (rest.clamp(0, 7200) + 15) * 1000;
            }
          }),
          child: const Text('+15 с'),
        ),
        if (rest > 0)
          IconButton(
            icon: const Icon(Icons.stop),
            tooltip: 'Сброс',
            onPressed: () => modify(() {
              w.restEnd = w.restLeft = null;
            }),
          ),
      ],
    );
  }

  Widget exercise(int i, Move m) {
    final prev = previous(m);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: title(m.ex.name)),
                PopupMenuButton<String>(
                  onSelected: (key) async {
                    switch (key) {
                      case 'replace':
                        await add(i);
                      case 'up':
                        await modify(
                          () => w.moves.insert(i - 1, w.moves.removeAt(i)),
                        );
                      case 'remove':
                        if (m.sets.isEmpty ||
                            await confirm(
                              context,
                              'Убрать упражнение и его подходы?',
                            )) {
                          await modify(() => w.moves.removeAt(i));
                        }
                    }
                  },
                  itemBuilder: (_) => [
                    if (i > 0)
                      const PopupMenuItem(value: 'up', child: Text('Выше')),
                    const PopupMenuItem(
                      value: 'replace',
                      child: Text('Заменить'),
                    ),
                    const PopupMenuItem(value: 'remove', child: Text('Убрать')),
                  ],
                ),
              ],
            ),
            if (m.target > 0)
              label(
                'По плану · ${m.target} подходов${m.goal > 0 ? " × ${m.goal}" : ""}${m.ex.kind.timed ? " с" : ""}',
              ),
            if (m.original != null)
              label(
                'Замена · ${allExercises.firstWhere((e) => e.id == m.original).name}',
                color: orange,
              ),
            if (prev != null && m.sets.isEmpty)
              label('В прошлый раз · ${setText(m.ex, prev)}'),
            for (final (n, a) in m.sets.indexed)
              item(
                '${n + 1}.  ${setText(m.ex, a)}',
                () => input(m, n),
                sub: [
                  if (a.warm) 'Разминка',
                  if (a.control) 'Контроль',
                  if (a.assisted) 'С помощью',
                  if (a.note.isNotEmpty) a.note,
                ].join(' · ').nullIfEmpty,
                tail: const Icon(Icons.check_circle_outline, color: green),
              ),
            gap(6),
            action('Подход', () => input(m), primary: false, icon: Icons.add),
            if (prev != null && !prev.warm && !prev.assisted)
              TextButton(
                onPressed: () {
                  if (repeatDelay.isRunning &&
                      repeatDelay.elapsedMilliseconds < 500) {
                    return;
                  }
                  repeatDelay
                    ..reset()
                    ..start();
                  submit(
                    m,
                    Entry(g: prev.g, reps: prev.reps, seconds: prev.seconds),
                    null,
                  );
                },
                child: Text('Повторить · ${setText(m.ex, prev)}'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (editing == null && diary.draft == null) return const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(
        title: Text(editing == null ? clock(w.seconds(nowMs())) : 'Редактор'),
        actions: [
          if (editing == null)
            IconButton(
              tooltip: 'Пауза занятия',
              icon: Icon(
                w.paused == null ? Icons.pause_circle : Icons.play_circle,
              ),
              onPressed: () => modify(() => w.togglePause(nowMs())),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (editing == null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: restTimer(),
              ),
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.all(16),
                children: [
                  title(workoutName(w)),
                  label('${stamp(w.day)} · ${workingSets(w.work.length)}'),
                  if (w.paused != null)
                    label('Таймер занятия на паузе', color: orange),
                  if (w.plan != null)
                    label(
                      'Для зачёта: ${diary.slot(w.day)!.count(w)} из ${diary.slot(w.day)!.requiredSets}',
                    ),
                  gap(),
                  for (final (i, m) in w.moves.indexed) exercise(i, m),
                  action(
                    'Добавить упражнение',
                    () => add(),
                    icon: Icons.add,
                    primary: false,
                  ),
                  item(
                    'Заметка',
                    () {
                      final text = TextEditingController(text: w.note);
                      sheet<void>(
                        context,
                        'Заметка',
                        (c, _) => [
                          field(text, 'О тренировке', lines: 3),
                          gap(),
                          action('Сохранить', () async {
                            if (await modify(() => w.note = text.text) &&
                                c.mounted) {
                              close(c);
                            }
                          }),
                        ],
                      );
                    },
                    sub: w.note.nullIfEmpty,
                    icon: Icons.edit_note,
                  ),
                  if (editing == null)
                    item('Отменить тренировку', () async {
                      if (await confirm(
                            context,
                            'Удалить черновик и введённые подходы?',
                            yes: 'Удалить',
                          ) &&
                          await store.change((j) => j.draft = null) &&
                          context.mounted) {
                        close(context);
                      }
                    }, color: red),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
              child: action(
                editing == null ? 'Завершить' : 'Сохранить изменения',
                finish,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
