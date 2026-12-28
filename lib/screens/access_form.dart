part of 'access.dart';

// Fill unused height before the actions. On a short viewport the whole
// form scrolls and the fields keep their intrinsic height.
Widget _formWithActions(List<Widget> fields, List<Widget> actions) => Column(
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.page - Space.action,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: fields,
      ),
    ),
    if (actions.isNotEmpty)
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: actions),
  ],
);

class _AccessForm extends StatefulWidget {
  const _AccessForm({required this.create});
  final bool create;

  @override
  State<_AccessForm> createState() => _AccessFormState();
}

class _AccessFormState extends State<_AccessForm> {
  static const _names = ['Логин', 'Пароль', 'Повторите пароль'];
  final _text = List.generate(3, (_) => TextEditingController());
  final _focus = List.generate(3, (_) => FocusNode());
  final _visible = [true, false, false];
  final _checked = <int>{};
  final _scroll = ScrollController();
  final _buttonKey = GlobalKey();
  final _blocks = List.generate(3, (_) => GlobalKey());
  Object? _pendingLogin;
  bool _lateConflict = false, _waiting = false;
  Timer? _waitTimer;
  (int, int?)? _confirmed;
  AccessFailure? _failure;
  bool _busy = false, _committing = false;
  bool _level = false, _adult = false;
  String _group = '';
  final _weight = TextEditingController();
  final _height = TextEditingController();
  final _weightFocus = FocusNode();
  final _heightFocus = FocusNode();
  int? get _grams => RegistrationLevel.parseWeight(_weight.text);
  int? get _heightCm => RegistrationLevel.parseHeight(_height.text);
  double _inset = 0;
  bool get _create => widget.create;
  String get _login => _text[0].text;
  String get _password => _text[1].text;
  bool get _matching => _password == _text[2].text;
  bool get _taken => _failure?.problem == AccessProblem.taken;
  bool get _retry =>
      _failure?.problem == AccessProblem.offline ||
      _failure?.problem == AccessProblem.storage;
  bool get _valid =>
      !_busy &&
      !_taken &&
      _failure?.problem != AccessProblem.denied &&
      _login.isNotEmpty &&
      _password.isNotEmpty &&
      (!_level ||
          (_grams != null &&
              (_height.text.trim().isEmpty || _heightCm != null) &&
              _group.isNotEmpty &&
              _adult)) &&
      (!_create ||
          (loginError(_login) == null &&
              passwordError(_password) == null &&
              _matching));

  @override
  void initState() {
    super.initState();
    for (final focus in [_weightFocus, _heightFocus]) {
      focus.addListener(() {
        if (mounted && _level && !_busy) setState(() {});
      });
    }
    for (final (i, node) in _focus.indexed) {
      node.addListener(() {
        if (!mounted || _busy) return;
        if (!node.hasFocus) setState(() => _checked.add(i));
        if (node.hasFocus) _revealField();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if (_inset != inset) {
      _inset = inset;
      _revealField();
    }
  }

  void _revealField() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _level) return;
      if (_inset == 0) {
        if (!_busy) _scroll.jumpTo(0);
        return;
      }
      final i = _focus.indexWhere((node) => node.hasFocus);
      final target = i < 0 ? null : _blocks[i].currentContext;
      if (target == null) return;
      final last = i == (_create ? 2 : 1);
      if (last && _buttonKey.currentContext != null) {
        Scrollable.ensureVisible(_buttonKey.currentContext!, alignment: 1);
      }
      Scrollable.ensureVisible(target, alignment: .3);
    });
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    _weight.dispose();
    _height.dispose();
    _weightFocus.dispose();
    _heightFocus.dispose();
    for (final node in _focus) {
      node.dispose();
    }
    for (final field in _text) {
      field.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  bool get _current => mounted && ModalRoute.of(context)?.isCurrent == true;

  void _step(bool level) {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _level = level;
      _failure = null;
    });
  }

  Future<void> _submit() async {
    if (_busy || !_current) return;
    if (!_valid) {
      setState(() => _checked.addAll([0, 1, 2]));
      return;
    }
    if (_create && !_level) {
      final login = _login;
      if (_pendingLogin != null) return;
      final request = Object();
      setState(() {
        _pendingLogin = request;
        _failure = null;
      });
      try {
        final suggestion = await store.accounts.suggestedLogin(login);
        if (!_current || login != _login || _pendingLogin != request) return;
        if (suggestion != null) {
          setState(
            () => _failure = AccessFailure(AccessProblem.taken, suggestion),
          );
        } else if (_valid) {
          _step(true);
        }
      } catch (_) {
        if (_current && request == _pendingLogin) {
          setState(() => _failure = const AccessFailure(AccessProblem.storage));
        }
      } finally {
        if (mounted && request == _pendingLogin) {
          setState(() => _pendingLogin = null);
        }
      }
      return;
    }
    if (_level && _confirmed != (_grams, _heightCm)) {
      final unusual = [
        if (_grams! < 20000 || _grams! > 500000)
          '${numText(_grams! / 1000, 3)} кг',
        if (_heightCm != null && (_heightCm! < 50 || _heightCm! > 270))
          '$_heightCm см',
      ];
      if (unusual.isNotEmpty) {
        if (!await confirm(
              context,
              'Вы указали ${unusual.join(" и ")}. Проверьте запятую.',
              yes: 'Оставить как есть',
              no: 'Исправить',
            ) ||
            !_current) {
          return;
        }
        _confirmed = (_grams!, _heightCm);
      }
    }
    if (!mounted) return;
    final level = _level
        ? RegistrationLevel(_grams!, _group, adult: _adult, heightCm: _heightCm)
        : null;
    setState(() {
      _busy = true;
      _failure = null;
    });
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    FocusScope.of(context).unfocus();
    try {
      final art = _create ? await StartArt.load() : null;
      if (!_current) return;
      final result = await store.accounts.authenticate(
        _login,
        _password,
        create: _create,
      );
      if (!_current) return;
      if (!_create) {
        _waitTimer = Timer(
          reduced
              ? const Duration(seconds: 1)
              : sunriseDuration + const Duration(milliseconds: 1540),
          () {
            if (mounted && _busy) setState(() => _waiting = true);
          },
        );
      }
      final entered = await store.enter(
        result,
        level: level,
        recover: () => recoverAtLogin(context, result.profile),
        stillHere: () => _current,
        committing: () => setState(() => _committing = true),
      );
      if (!mounted || !_current) return;
      _waitTimer?.cancel();
      if (!entered) throw const AccessFailure(AccessProblem.storage);
      // Never offer to save local credentials over the sunrise.
      TextInput.finishAutofillContext(shouldSave: false);
      _root(
        context,
        AccessScreen(
          login: result.profile.login!,
          art: art,
          category: level == null ? null : categoryText(category(level.weight)),
        ),
        250,
      );
    } catch (e) {
      if (!_current) return;
      setState(() {
        _busy = _committing = false;
        _checked.add(0);
        _failure = e is AccessFailure
            ? e
            : const AccessFailure(AccessProblem.storage);
        _waitTimer?.cancel();
        _waiting = false;
        if (_taken) {
          _lateConflict = _level;
          _level = false;
        }
      });
    }
  }

  String? _error(int i) {
    if (i == 0 && _taken) return 'Этот логин уже занят';
    if (!_checked.contains(i)) return null;
    if (!_create) {
      if (i != 0) return _password.isEmpty ? 'Введите пароль' : null;
      return loginError(_login);
    }
    return switch (i) {
      0 => loginError(_login),
      1 => passwordError(_password),
      _ =>
        _text[2].text.isEmpty
            ? 'Повторите пароль'
            : _matching || _password.isEmpty
            ? null
            : 'Пароли не совпадают',
    };
  }

  void _changed(int i) {
    setState(() {
      if (i == 0 || !_taken) _failure = null;
      if (i == 0) {
        _pendingLogin = null;
        _lateConflict = false;
      }
      if (_checked.contains(i) && _inset > 0) _revealField();
    });
  }

  Widget _input(int i) {
    final password = i != 0;
    final last = i == (_create ? 2 : 1);
    final error = _error(i);
    final initial =
        i == 0 &&
        _checked.isEmpty &&
        _login.isEmpty &&
        !_focus.any((n) => n.hasFocus);
    return Semantics(
      // The keyboard hides the heading. Keep the whole editor attached when
      // its position in the form changes, including its platform IME session.
      key: ValueKey(i),
      label: _names[i],
      child: TextField(
        key: ValueKey('access-$i'),
        controller: _text[i],
        focusNode: _focus[i],
        readOnly: _busy,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        autocorrect: false,
        enableSuggestions: false,
        obscureText: !_visible[i],
        keyboardType: password
            ? TextInputType.visiblePassword
            : TextInputType.text,
        // An empty hint list would still allow Android to infer the field type.
        autofillHints: null,
        style: const TextStyle(
          fontSize: 16,
          color: Colors.white,
          letterSpacing: 0,
        ),
        onChanged: (_) => _changed(i),
        onEditingComplete: () {
          if (last) {
            _submit();
          } else {
            _focus[i + 1].requestFocus();
          }
        },
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        decoration: InputDecoration(
          constraints: const BoxConstraints(minHeight: 56),
          enabledBorder: _accessBorder(active: initial, invalid: error != null),
          focusedBorder: _accessBorder(active: true, invalid: error != null),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 16,
          ),
          suffixIcon: !password
              ? null
              : IconButton(
                  tooltip:
                      '${_visible[i] ? "Скрыть" : "Показать"} ${i == 1 ? "пароль" : "повтор пароля"}',
                  onPressed: _busy
                      ? null
                      : () => setState(() => _visible[i] = !_visible[i]),
                  icon: Icon(
                    _visible[i]
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 23,
                    color: muted,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _help(int i, double height) {
    final error = _error(i);
    final matches =
        i == 2 &&
        _matching &&
        _password.isNotEmpty &&
        passwordError(_password) == null &&
        !_busy;
    final text =
        error ??
        switch (i) {
          0 => '3–24 символа. Латинские буквы, цифры и _',
          1 => 'Не менее $minimumPasswordLength символов',
          _ => matches ? 'Пароли совпадают' : '',
        };
    final suggested = i == 0 ? _failure?.suggestion : null;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runSpacing: Space.inset,
        children: [
          if (text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 5, 2, 0),
              child: Semantics(
                liveRegion: true,
                child: label(
                  text,
                  size: MediaQuery.sizeOf(context).width < 350 ? 13 : 14,
                  color: error != null
                      ? red
                      : matches
                      ? green
                      : muted,
                ),
              ),
            ),
          if (i == 0 && _lateConflict && _taken)
            label('Данные анкеты сохранены'),
          if (suggested != null)
            TextButton(
              onPressed: () {
                _text[0].value = TextEditingValue(
                  text: suggested,
                  selection: TextSelection.collapsed(offset: suggested.length),
                );
                _changed(0);
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
              ),
              child: Text('Взять $suggested'),
            ),
        ],
      ),
    );
  }

  Widget _feedback(double height) {
    final message = switch (_failure?.problem) {
      AccessProblem.denied when loginError(_login) != null => null,
      AccessProblem.denied => 'Не удалось войти. Проверьте логин и пароль.',
      AccessProblem.offline => 'Нет подключения к интернету. Проверьте сеть.',
      AccessProblem.storage =>
        'Не удалось открыть дневник. Проверьте свободное место и повторите попытку.',
      _ => null,
    };
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: message == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  liveRegion: true,
                  child: label(message, color: red),
                ),
              ),
            ),
    );
  }

  Widget _switch() => TextButton(
    onPressed: () {
      if (!_current) return;
      FocusScope.of(context).unfocus();
      Navigator.of(
        context,
      ).pushReplacement(_fade(context, _AccessForm(create: !_create), 140));
    },
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: Space.inset,
      children: [
        label(_create ? 'Уже есть аккаунт?' : 'Нет аккаунта?', size: 16),
        Text(
          _create ? 'Войти' : 'Создать аккаунт',
          style: const TextStyle(
            color: AppColors.orange,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  Widget _submitButton() {
    if (_create) {
      return Padding(
        key: _buttonKey,
        padding: EdgeInsets.only(bottom: _inset > 0 ? 16 : 0),
        child: action(
          _pendingLogin == null ? 'Далее' : 'Проверяем логин…',
          _pendingLogin == null && _valid ? _submit : null,
          fontSize: 17,
          accent: _valid,
        ),
      );
    }
    final (label, icon) = switch ((_busy, _retry)) {
      (true, _) => (_waiting ? 'Открываем дневник…' : 'Входим…', null),
      (_, true) => ('Повторить', Icons.refresh_rounded),
      _ => ('Войти', null),
    };
    return Padding(
      key: _buttonKey,
      padding: EdgeInsets.only(bottom: _inset > 0 ? 16 : 0),
      child: action(
        label,
        _valid ? _submit : null,
        fontSize: 17,
        icon: icon,
        accent: _valid,
        busy: _busy,
      ),
    );
  }

  Widget _fields(_Layout layout) {
    final keyboard = layout == _Layout.keyboard;
    final narrow =
        layout == _Layout.narrow ||
        (layout == _Layout.login && MediaQuery.sizeOf(context).height < 840);
    return AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: _formWithActions(
        [
          if (!keyboard) ...[
            _Heading(_create ? 'Регистрация' : 'Вход', form: true),
            gap(layout.titleGap),
          ],
          if (!_create && !keyboard) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: label(
                'Введите данные аккаунта, созданного на этом телефоне.',
                size: 16,
              ),
            ),
            gap(narrow ? 24 : 46),
          ],
          for (int i = 0; i < (_create ? 3 : 2); i++)
            Column(
              key: _blocks[i],
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: label(
                    _names[i],
                    size: 15,
                    color: AppColors.text,
                    bold: true,
                  ),
                ),
                gap(7),
                _input(i),
                if (_create || _error(i) != null) _help(i, 0),
                if (i < (_create ? 2 : 1)) gap(keyboard || narrow ? 14 : 20),
              ],
            ),
          _feedback(
            keyboard
                ? 6
                : _create
                ? Space.inset
                : Space.page,
          ),
        ],
        [
          _submitButton(),
          if (!_busy && !keyboard) ...[gap(narrow ? 12 : 26), _switch()],
        ],
      ),
    );
  }

  Widget _levelFields(_Layout layout) => _LevelFields(
    layout: layout,
    busy: _busy,
    weight: _weight,
    height: _height,
    weightFocus: _weightFocus,
    heightFocus: _heightFocus,
    group: _group,
    adult: _adult,
    error: _retry ? _feedback(0) : null,
    onChange: (group, adult) => setState(() {
      _failure = null;
      _group = group;
      _adult = adult;
    }),
    submit: _valid ? _submit : null,
  );

  Widget _content(BuildContext context, BoxConstraints box) {
    final padding = MediaQuery.viewPaddingOf(context);
    final top = math.max(31.0, padding.top + 4);
    final width = math.min(box.maxWidth, 480.0);
    final layout = switch ((_inset > 0, _create)) {
      (true, _) => _Layout.keyboard,
      (_, false) => _Layout.login,
      _ when width <= 375 || box.maxHeight < 810 => _Layout.narrow,
      _ => _Layout.register,
    };
    final height = math.max(width * layout.ratio, top + 54);
    final keyboard = layout == _Layout.keyboard;
    // Keep the back button and logo outside the scrollable form even at
    // large font sizes. R21 crops the panorama above the first visible field.
    final header = keyboard ? height : top + 48;
    final formTop = math.max(
      0.0,
      (_level ? _levelTop(layout, height) : height - layout.overlap) - header,
    );
    final formBottom = keyboard
        ? 18.0
        : padding.bottom + (_level ? Space.field : 21);
    final available = math.max(
      0.0,
      box.maxHeight - header - formTop - formBottom,
    );
    return Center(
      child: SizedBox(
        width: width,
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: height,
              child: Opacity(
                opacity: keyboard ? .16 : 1,
                child: SvgPicture.asset(
                  'design/assets/auth/${layout == _Layout.login ? "register" : layout.name}.svg',
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                ),
              ),
            ),
            Positioned.fill(
              top: header,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(
                  Space.action,
                  formTop,
                  Space.action,
                  formBottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: available),
                  child: _level ? _levelFields(layout) : _fields(layout),
                ),
              ),
            ),
            Positioned(
              top: top,
              left: 7,
              right: 4,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  logo(width: _create ? math.min(101, width * .31) : 101),
                  if (_create)
                    Positioned(
                      right: 14,
                      child: SizedBox(
                        width: math.min(84, width * .25),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: label('Шаг ${_level ? 2 : 1} из 2', size: 14),
                        ),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BackButton(
                      style: IconButton.styleFrom(padding: EdgeInsets.zero),
                      color: Colors.white,
                      onPressed: () {
                        if (_level) {
                          if (!_busy) _step(false);
                        } else {
                          Navigator.of(context).maybePop();
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_level && !_committing,
    onPopInvokedWithResult: (popped, _) {
      if (!popped && _level && !_busy) _step(false);
    },
    child: Scaffold(
      backgroundColor: nightColor,
      body: LayoutBuilder(builder: _content),
    ),
  );
}

enum _Layout {
  register(252 / 402, 14, 32),
  login(252 / 402, 14, 20),
  narrow(211 / 360, 10, 26),
  keyboard(90 / 360, -10, 0);

  const _Layout(this.ratio, this.overlap, this.titleGap);
  final double ratio, overlap, titleGap;
}

OutlineInputBorder _accessBorder({
  required bool active,
  required bool invalid,
}) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(14),
  borderSide: BorderSide(
    color: invalid
        ? red
        : active
        ? AppColors.orange
        : const Color(0xff484951),
    width: active || invalid ? 2 : 1,
  ),
);
