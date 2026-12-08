import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_onboarding/core/backend/setup_backend.dart';
import 'package:mechanix_onboarding/features/onboarding/cubit/onboarding_cubit.dart';
import 'package:mechanix_onboarding/features/onboarding/cubit/onboarding_state.dart';

/// Walks a fresh wizard to the account page and fills in a name and password.
Future<OnboardingCubit> _accountPage(String password) async {
  final cubit = OnboardingCubit(FakeSetupBackend(delay: Duration.zero));
  await cubit.load();
  // Welcome -> keyboard -> time zone -> account.
  for (var i = 0; i < 3; i++) {
    await cubit.next();
  }
  cubit.setFullName('Ada Lovelace');
  cubit.setPassword(password);
  cubit.setPasswordConfirmation(password);
  return cubit;
}

void main() {
  test('a password the checker refuses is reported on the account page', () async {
    final cubit = await _accountPage('abc');
    expect(cubit.state.step, OnboardingStep.account);

    await cubit.next();

    expect(cubit.state.step, OnboardingStep.account);
    expect(cubit.state.passwordError, 'Use at least 6 characters');
    await cubit.close();
  });

  test('changing the password clears the checker message', () async {
    final cubit = await _accountPage('abc');
    await cubit.next();
    expect(cubit.state.passwordError, isNotNull);

    cubit.setPassword('abcdef-long');

    expect(cubit.state.passwordError, isNull);
    await cubit.close();
  });
}
