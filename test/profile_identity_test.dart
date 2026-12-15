import 'package:flutter_test/flutter_test.dart';
import 'package:peakit/accounts.dart';
import 'package:peakit/screens/profile_screen.dart';
import 'package:peakit/ui.dart';
import 'package:peakit/widgets/sunrise.dart';

void main() {
  setUp(() {
    store.profile = Profile.guest;
    store.data = Journal()..name = 'Старое имя';
    store.refresh();
  });

  for (final width in [320.0, 402.0]) {
    testWidgets('Login overrides an imported display name at $width dp', (
      t,
    ) async {
      final login = width == 320 ? 'W' * 24 : 'Summit_Case';
      store.profile = Profile('session', login);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 810);
      addTearDown(t.view.reset);
      final day = today();
      diary.history.add(
        Session(
          day,
          [
            Move(catalog.first, sets: [Entry(g: 100000, reps: 5)]),
          ],
          start: day * millis,
          end: day * millis + 2400000,
        ),
      );
      await t.pumpWidget(
        const MaterialApp(home: Scaffold(body: ProfileScreen())),
      );
      await t.pumpAndSettle();
      expect(find.text('Старое имя'), findsNothing);
      expect(find.text('Последний рекорд'), findsOneWidget);
      final heading = find.text(login).first;
      expect(
        t.getTopLeft(heading).dy,
        lessThan(t.getTopLeft(find.text('Программы')).dy),
      );
      await t.tap(heading);
      await t.pumpAndSettle();
      expect(find.text('Ник и логин'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await t.tap(find.byIcon(Icons.landscape));
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(diary.avatar, 3);
      expect(diary.name, 'Старое имя');
      expect(store.profile!.login, login);
      expect(heading, findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Guest can still edit the name without changing a login', (
    t,
  ) async {
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProfileScreen())),
    );
    await t.tap(find.text('Старое имя'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), ' Ирина ');
    await t.tap(find.text('Сохранить'));
    await t.pumpAndSettle();
    expect(diary.name, 'Ирина');
    expect(find.text('Ирина'), findsOneWidget);
    expect(store.profile!.login, isNull);
  });

  testWidgets('Turning vibration back on previews the sunrise for an account', (
    t,
  ) async {
    store.profile = const Profile('session', 'Peak');
    final calls = <Object?>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(local, (call) async {
      expect(call.method, 'sunriseHaptics');
      calls.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(local, null));
    await t.pumpWidget(const MaterialApp(home: Settings()));
    final toggle = find.text('Вибрация');
    await t.ensureVisible(toggle);
    await t.pumpAndSettle();
    expect(calls, isEmpty);
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(diary.vibrate, isFalse);
    expect(calls, [null]);
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(diary.vibrate, isTrue);
    expect(calls, [null, sunrisePulses(sunriseCueMs)]);
  });
}
