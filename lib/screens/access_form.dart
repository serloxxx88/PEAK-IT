part of 'access.dart';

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
  AccessFailure? _failure;
  bool _busy = false, _committing = false;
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
      (!_create ||
          (loginError(_login) == null &&
              passwordError(_password) == null &&
              _matching));

  @override
  void initState() {
    super.initState();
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
      if (!mounted || !_scroll.hasClients) return;
      if (_inset == 0) {
        if (!_busy) _scroll.jumpTo(0);
        return;
      }
      final i = _focus.indexWhere((node) => node.hasFocus);
      final target = i < 0 ? null : _focus[i].context;
      if (target == null) return;
      final last = i == (_create ? 2 : 1);
      if (last && _buttonKey.currentContext != null) {
        Scrollable.ensureVisible(_buttonKey.currentContext!, alignment: 1);
      }
      Scrollable.ensureVisible(
        target,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  @override
  void dispose() {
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

  Future<void> _submit() async {
    if (_busy || !_current) return;
    if (!_valid) {
      setState(() => _checked.addAll([0, 1, 2]));
      return;
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    FocusScope.of(context).unfocus();
    try {
      final result = await store.accounts.authenticate(
        _login,
        _password,
        create: _create,
      );
      if (!_current) return;
      final entered = await store.enter(
        result,
        stillHere: () => _current,
        committing: () => setState(() => _committing = true),
      );
      if (!mounted || !_current) return;
      if (!entered) throw const AccessFailure(AccessProblem.storage);
      TextInput.finishAutofillContext();
      _root(
        context,
        AccessScreen(login: result.profile.login!, created: _create),
        250,
      );
    } catch (e) {
      if (!_current) return;
      setState(() {
        _busy = _committing = false;
        _failure = e is AccessFailure
            ? e
            : const AccessFailure(AccessProblem.storage);
      });
    }
  }

  String? _error(int i) {
    if (i == 0 && _taken) return 'Этот логин уже занят';
    if (!_create || !_checked.contains(i)) return null;
    return switch (i) {
      0 => loginError(_login),
      1 => passwordError(_password),
      _ => _matching ? null : 'Пароли не совпадают',
    };
  }

  void _changed(int i) {
    setState(() {
      if (i == 0 || !_taken) _failure = null;
      if (i == 2 && _focus[i].hasFocus) _checked.remove(2);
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
    final theme = Theme.of(context).inputDecorationTheme;
    return TextField(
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
      autofillHints: [
        if (!password)
          _create ? AutofillHints.newUsername : AutofillHints.username
        else
          _create ? AutofillHints.newPassword : AutofillHints.password,
      ],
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
        labelText: _names[i],
        floatingLabelBehavior: initial
            ? FloatingLabelBehavior.always
            : FloatingLabelBehavior.auto,
        floatingLabelStyle: error != null || initial
            ? TextStyle(
                color: error == null ? orange : red,
                fontWeight: FontWeight.w500,
              )
            : null,
        enabledBorder: error != null
            ? theme.errorBorder
            : initial
            ? theme.focusedBorder
            : null,
        focusedBorder: error != null ? theme.errorBorder : null,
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
          0 => '3–24 символа, латиница, цифры и _',
          1 => 'Не менее $minimumPasswordLength символов',
          _ => matches ? 'Пароли совпадают' : '',
        };
    final suggested = i == 0 ? _failure?.suggestion : null;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          if (text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 7, 2, 2),
              child: Semantics(
                liveRegion: true,
                child: label(
                  text,
                  size: 13,
                  color: error != null
                      ? red
                      : matches
                      ? green
                      : muted,
                ),
              ),
            ),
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
      spacing: 6,
      children: [
        label(_create ? 'Уже есть аккаунт?' : 'Нет аккаунта?', size: 15),
        Text(
          _create ? 'Войти' : 'Создать аккаунт',
          style: const TextStyle(
            color: AppColors.orange,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  Widget _submitButton() {
    final (label, icon) = switch ((_busy, _retry, _create)) {
      (true, _, true) => ('Создаём аккаунт…', null),
      (true, _, false) => ('Входим…', null),
      (_, true, _) => ('Повторить', Icons.refresh_rounded),
      (_, _, true) => ('Создать аккаунт', Icons.person_add_alt_1),
      _ => ('Войти', Icons.login),
    };
    return Padding(
      key: _buttonKey,
      padding: EdgeInsets.only(bottom: _inset > 0 ? 16 : 0),
      child: action(
        label,
        _valid ? _submit : null,
        icon: icon,
        warm: true,
        busy: _busy,
      ),
    );
  }

  Widget _fields(_Layout layout) {
    final keyboard = layout == _Layout.keyboard;
    return AutofillGroup(
      onDisposeAction: AutofillContextAction.cancel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!keyboard) ...[
            _Heading(_create ? 'Регистрация' : 'Вход', form: true),
            gap(layout.titleGap),
          ],
          _input(0),
          if (_create) _help(0, 48) else gap(27),
          _input(1),
          if (_create) ...[
            _help(1, 48),
            _input(2),
            _help(2, keyboard ? 42 : 36),
          ],
          _feedback(keyboard && !_create ? 40 : layout.feedback),
          _submitButton(),
          if (!_busy && !keyboard) ...[gap(16), _switch()],
        ],
      ),
    );
  }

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
                  'design/assets/auth/${layout.name}.svg',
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
                  18,
                  height - header - layout.overlap,
                  18,
                  keyboard ? 18 : padding.bottom + 20,
                ),
                child: _fields(layout),
              ),
            ),
            Positioned(
              top: top,
              left: 4,
              right: 4,
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  logo(width: 101),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: BackButton(
                      color: Colors.white,
                      onPressed: () => Navigator.of(context).maybePop(),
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
    canPop: !_committing,
    child: Scaffold(
      backgroundColor: nightColor,
      body: LayoutBuilder(builder: _content),
    ),
  );
}

// Measurements in logical pixels from R02, R15, R20 and R21.
enum _Layout {
  register(252 / 402, 7, 34, 49),
  login(302 / 402, 1, 39, 94),
  narrow(211 / 360, 5, 26, 35),
  keyboard(90 / 360, -10, 0, 0);

  const _Layout(this.ratio, this.overlap, this.titleGap, this.feedback);
  final double ratio, overlap, titleGap, feedback;
}
