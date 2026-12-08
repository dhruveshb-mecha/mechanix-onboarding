import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_onboarding/core/backend/setup_backend.dart';
import 'package:mechanix_onboarding/core/backend/system_settings.dart';
import 'package:mechanix_onboarding/features/onboarding/cubit/onboarding_cubit.dart';

/// Records what the wizard applies to the running system as it is picked.
class RecordingSettings implements SystemSettings {
  final List<String> calls = [];

  @override
  Future<void> setTimezone(String timezone) async => calls.add('tz:$timezone');

  @override
  Future<void> setLocale(String locale) async => calls.add('locale:$locale');

  @override
  Future<void> setKeymap(String layout) async => calls.add('keymap:$layout');
}

/// Fails like a system service would when a value is refused.
class RefusingSettings implements SystemSettings {
  @override
  Future<void> setTimezone(String timezone) => Future.error('refused');

  @override
  Future<void> setLocale(String locale) => Future.error('refused');

  @override
  Future<void> setKeymap(String layout) => Future.error('refused');
}

void main() {
  test('each pick is applied to the system right away', () async {
    final settings = RecordingSettings();
    final cubit = OnboardingCubit(
      FakeSetupBackend(delay: Duration.zero),
      settings: settings,
    );
    await cubit.load();

    cubit.selectLocale('en_US.UTF-8');
    cubit.selectKeymap('de');
    cubit.selectTimezone('Europe/Berlin');
    await Future<void>.delayed(Duration.zero);

    expect(settings.calls, [
      'locale:en_US.UTF-8',
      'keymap:de',
      'tz:Europe/Berlin',
    ]);
    expect(cubit.state.timezone, 'Europe/Berlin');
    await cubit.close();
  });

  test('a refused preview does not stop the wizard', () async {
    final cubit = OnboardingCubit(
      FakeSetupBackend(delay: Duration.zero),
      settings: RefusingSettings(),
    );
    await cubit.load();

    cubit.selectTimezone('Europe/Berlin');
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.timezone, 'Europe/Berlin');
    expect(cubit.state.errorMessage, isNull);
    await cubit.close();
  });

  test('without a settings client (fake mode) nothing is applied', () async {
    final cubit = OnboardingCubit(FakeSetupBackend(delay: Duration.zero));
    await cubit.load();
    cubit.selectTimezone('UTC');
    expect(cubit.state.timezone, 'UTC');
    await cubit.close();
  });
}
