import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_onboarding/core/backend/models.dart';
import 'package:mechanix_onboarding/core/backend/setup_backend.dart';
import 'package:mechanix_onboarding/main.dart';

Future<void> _tapNext(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('next-button')));
  await tester.pumpAndSettle();
}

void _useSquarePanel(WidgetTester tester) {
  // Comet's 3.92" square panel, logical pixels.
  tester.view.physicalSize = const Size(540, 620);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('walks through every page and applies once', (tester) async {
    _useSquarePanel(tester);
    final backend = FakeSetupBackend(delay: Duration.zero);
    await tester.pumpWidget(OnboardingApp(backend: backend));
    await tester.pumpAndSettle();

    // Language, keyboard and time zone start from the system's values.
    expect(find.text('Welcome'), findsOneWidget);
    await tester.tap(find.byKey(const Key('option-en_US.UTF-8')));
    await tester.pump();
    await _tapNext(tester);

    expect(find.text('Keyboard'), findsOneWidget);
    await tester.tap(find.byKey(const Key('option-de')));
    await tester.pump();
    await _tapNext(tester);

    expect(find.text('Time zone'), findsOneWidget);
    await _tapNext(tester);

    // Account: Next stays disabled until the form is valid.
    expect(find.text('About you'), findsOneWidget);
    final next = find.byKey(const Key('next-button'));
    expect(tester.widget<FilledButton>(next).onPressed, isNull);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Ada Lovelace');
    await tester.pump();
    // The username is suggested from the name.
    expect(find.widgetWithText(TextField, 'ada'), findsOneWidget);
    await tester.enterText(fields.at(2), 'correct horse');
    await tester.enterText(fields.at(3), 'correct horse');
    await tester.pump();
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await _tapNext(tester);

    // PIN: a mismatch blocks Finish; a match applies.
    expect(find.text('Lock screen PIN'), findsOneWidget);
    final pinFields = find.byType(TextField);
    await tester.enterText(pinFields.at(0), '1234');
    await tester.enterText(pinFields.at(1), '1235');
    await tester.pump();
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tester.enterText(pinFields.at(1), '1234');
    await tester.pump();
    await _tapNext(tester);

    expect(find.textContaining('All set, Ada'), findsOneWidget);
    expect(backend.applied, hasLength(1));
    final request = backend.applied.single;
    expect(request.username, 'ada');
    expect(request.fullName, 'Ada Lovelace');
    expect(request.keymap, 'de');
    expect(request.locale, 'en_US.UTF-8');
    expect(request.timezone, 'Asia/Kolkata');
    expect(request.pin, '1234');

    // "Start" shows an endless spinner while the device restarts, so settle by
    // hand instead of pumpAndSettle.
    await tester.tap(find.byKey(const Key('next-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(backend.finished, isTrue);
    expect(find.text('Restarting…'), findsOneWidget);
  });

  testWidgets('Ctrl+Enter goes forward and Alt+Left goes back', (tester) async {
    _useSquarePanel(tester);
    await tester.pumpWidget(
      OnboardingApp(backend: FakeSetupBackend(delay: Duration.zero)),
    );
    await tester.pumpAndSettle();

    Future<void> chord(LogicalKeyboardKey mod, LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(mod);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(mod);
      await tester.pumpAndSettle();
    }

    expect(find.text('Welcome'), findsOneWidget);
    await chord(LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.enter);
    expect(find.text('Keyboard'), findsOneWidget);
    await chord(LogicalKeyboardKey.altLeft, LogicalKeyboardKey.arrowLeft);
    expect(find.text('Welcome'), findsOneWidget);
  });

  testWidgets('skipping the PIN applies without one', (tester) async {
    _useSquarePanel(tester);
    final backend = FakeSetupBackend(delay: Duration.zero);
    await tester.pumpWidget(OnboardingApp(backend: backend));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await _tapNext(tester);
    }
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Grace');
    await tester.enterText(fields.at(2), 'hopper99');
    await tester.enterText(fields.at(3), 'hopper99');
    await tester.pump();
    await _tapNext(tester);

    await tester.tap(find.byKey(const Key('skip-pin')));
    await tester.pumpAndSettle();
    expect(backend.applied.single.pin, isNull);
  });

  testWidgets('a taken username is reported and blocks progress', (tester) async {
    _useSquarePanel(tester);
    final backend = FakeSetupBackend(delay: Duration.zero);
    await tester.pumpWidget(OnboardingApp(backend: backend));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await _tapNext(tester);
    }
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Jack Sparrow'); // -> "jack", taken
    await tester.enterText(fields.at(2), 'blackpearl');
    await tester.enterText(fields.at(3), 'blackpearl');
    await tester.pump();
    await _tapNext(tester);

    expect(find.text('About you'), findsOneWidget);
    expect(find.text('That username is already in use'), findsOneWidget);
    expect(backend.applied, isEmpty);
  });

  testWidgets('falls back to offered values when the system default is not listed',
      (tester) async {
    _useSquarePanel(tester);
    final backend = _FreshImageBackend();
    await tester.pumpWidget(OnboardingApp(backend: backend));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await _tapNext(tester);
    }
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Alan');
    await tester.enterText(fields.at(2), 'enigma-42');
    await tester.enterText(fields.at(3), 'enigma-42');
    await tester.pump();
    await _tapNext(tester);
    await tester.tap(find.byKey(const Key('skip-pin')));
    await tester.pumpAndSettle();

    final r = backend.applied.single;
    expect(r.locale, 'en_US.UTF-8'); // preferred, not C.UTF-8
    expect(r.keymap, 'us'); // preferred, not the unknown "xx"
    expect(r.timezone, 'Africa/Cairo'); // first offered
  });

  testWidgets('a helper refusal sends the user back to the account page',
      (tester) async {
    _useSquarePanel(tester);
    final backend = _RefusingBackend();
    await tester.pumpWidget(OnboardingApp(backend: backend));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await _tapNext(tester);
    }
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Linus');
    await tester.enterText(fields.at(2), 'torvalds1');
    await tester.enterText(fields.at(3), 'torvalds1');
    await tester.pump();
    await _tapNext(tester);
    await tester.tap(find.byKey(const Key('skip-pin')));
    await tester.pumpAndSettle();

    expect(find.text('About you'), findsOneWidget);
    expect(find.text('Username was taken meanwhile'), findsOneWidget);
  });
}

class _FreshImageBackend extends FakeSetupBackend {
  _FreshImageBackend() : super(delay: Duration.zero);

  // A fresh image reports C.UTF-8, which the list does not offer.
  @override
  Future<SetupLists> loadLists() async {
    final lists = await super.loadLists();
    return SetupLists(
      locales: lists.locales,
      keymaps: lists.keymaps,
      timezones: lists.timezones,
      currentLocale: 'C.UTF-8',
      currentKeymap: 'xx',
      currentTimezone: 'Nowhere/Land',
    );
  }
}

class _RefusingBackend extends FakeSetupBackend {
  _RefusingBackend() : super(delay: Duration.zero);

  @override
  Future<void> apply(SetupRequest request) async {
    throw const SetupException('Username was taken meanwhile', field: 'username');
  }
}
