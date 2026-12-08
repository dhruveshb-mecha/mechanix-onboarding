import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/backend/models.dart';
import '../../../core/backend/setup_backend.dart';
import '../../../core/backend/system_settings.dart';
import '../validators.dart';
import 'onboarding_state.dart';

class OnboardingCubit extends Cubit<OnboardingState> {
  OnboardingCubit(this._backend, {SystemSettings? settings})
    : _settings = settings,
      super(const OnboardingState());

  final SetupBackend _backend;

  /// Applies a choice to the running system as it is made. Null in the fake
  /// backend, so design work never changes the machine.
  final SystemSettings? _settings;

  Future<void> load() async {
    emit(state.copyWith(loadStatus: LoadStatus.loading));
    try {
      final lists = await _backend.loadLists();
      emit(
        state.copyWith(
          loadStatus: LoadStatus.ready,
          lists: lists,
          locale: _preselect(
            lists.currentLocale,
            [for (final o in lists.locales) o.id],
            prefer: const ['en_US.UTF-8', 'en_IN.UTF-8'],
          ),
          keymap: _preselect(
            lists.currentKeymap,
            [for (final o in lists.keymaps) o.id],
            prefer: const ['us'],
          ),
          timezone: _preselect(lists.currentTimezone, lists.timezones),
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          loadStatus: LoadStatus.failed,
          errorMessage: () => 'Could not reach the setup service ($e)',
        ),
      );
    }
  }

  /// The system's current value if the list offers it. A fresh image's locale
  /// is `C.UTF-8`, which is not offered, so fall back to a sensible choice
  /// rather than leaving nothing selected (the helper rejects unknown values).
  static String _preselect(
    String current,
    List<String> available, {
    List<String> prefer = const [],
  }) {
    if (available.contains(current)) return current;
    for (final p in prefer) {
      if (available.contains(p)) return p;
    }
    return available.isEmpty ? current : available.first;
  }

  // --- selections ---------------------------------------------------------

  void selectLocale(String id) {
    emit(state.copyWith(locale: id));
    _preview(() => _settings?.setLocale(id));
  }

  void selectKeymap(String id) {
    emit(state.copyWith(keymap: id));
    _preview(() => _settings?.setKeymap(id));
  }

  void selectTimezone(String id) {
    emit(state.copyWith(timezone: id));
    _preview(() => _settings?.setTimezone(id));
  }

  /// Best effort: a failed preview is not an error, because the final apply
  /// sets the same value again and reports real problems.
  void _preview(Future<void>? Function() change) {
    change()?.catchError((Object _) {});
  }

  // --- account fields -----------------------------------------------------

  void setFullName(String value) {
    emit(
      state.copyWith(
        fullName: value,
        username: state.usernameEdited
            ? null
            : Validators.suggestUsername(value),
        usernameError: () => null,
      ),
    );
  }

  void setUsername(String value) {
    emit(
      state.copyWith(
        username: value,
        usernameEdited: true,
        usernameError: () => null,
      ),
    );
  }

  void setPassword(String value) => emit(
    state.copyWith(password: value, passwordError: () => null),
  );
  void setPasswordConfirmation(String value) =>
      emit(state.copyWith(passwordConfirmation: value));
  void setPin(String value) => emit(state.copyWith(pin: value));
  void setPinConfirmation(String value) =>
      emit(state.copyWith(pinConfirmation: value));

  // --- validation ---------------------------------------------------------

  String? get fullNameError => Validators.fullName(state.fullName);

  String? get usernameProblem =>
      state.usernameError ?? Validators.username(state.username);

  String? get passwordProblem =>
      Validators.password(state.password, username: state.username);

  String? get confirmationProblem => Validators.passwordConfirmation(
    state.password,
    state.passwordConfirmation,
  );

  bool get accountValid =>
      fullNameError == null &&
      usernameProblem == null &&
      passwordProblem == null &&
      confirmationProblem == null;

  /// The PIN step is optional: empty means "use the password to unlock".
  bool get pinSkipped => state.pin.isEmpty && state.pinConfirmation.isEmpty;

  String? get pinProblem {
    if (pinSkipped) return null;
    final problem = Validators.pin(state.pin);
    if (problem != null) return problem;
    if (state.pin != state.pinConfirmation) return 'The PINs don’t match';
    return null;
  }

  // --- navigation ---------------------------------------------------------

  static const _order = OnboardingStep.values;

  void back() {
    final i = _order.indexOf(state.step);
    if (i > 0 && state.applyStatus != ApplyStatus.applying) {
      emit(state.copyWith(step: _order[i - 1]));
    }
  }

  /// Moves forward. Leaving the account page asks the helper whether the
  /// username is free; leaving the PIN page applies everything.
  Future<void> next() async {
    switch (state.step) {
      case OnboardingStep.account:
        if (!accountValid) return;
        try {
          await _backend.checkUsername(state.username);
        } on SetupException catch (e) {
          emit(state.copyWith(usernameError: () => e.message));
          return;
        } catch (e) {
          emit(
            state.copyWith(
              usernameError: () => 'Could not check the username ($e)',
            ),
          );
          return;
        }
        // The system's password checker decides the strength. Checked here,
        // on the account page, so a weak password is reported before the PIN.
        try {
          await _backend.checkPassword(state.username, state.password);
        } on SetupException catch (e) {
          emit(state.copyWith(passwordError: () => e.message));
          return;
        } catch (e) {
          emit(
            state.copyWith(
              passwordError: () => 'Could not check the password ($e)',
            ),
          );
          return;
        }
        emit(state.copyWith(step: OnboardingStep.pin));
      case OnboardingStep.pin:
        if (pinProblem != null) return;
        await _apply();
      case OnboardingStep.finish:
        await finish();
      default:
        final i = _order.indexOf(state.step);
        emit(state.copyWith(step: _order[i + 1]));
    }
  }

  Future<void> _apply() async {
    emit(
      state.copyWith(
        applyStatus: ApplyStatus.applying,
        errorMessage: () => null,
        errorField: () => null,
      ),
    );
    try {
      await _backend.apply(
        SetupRequest(
          locale: state.locale,
          keymap: state.keymap,
          timezone: state.timezone,
          fullName: state.fullName.trim(),
          username: state.username,
          password: state.password,
          pin: pinSkipped ? null : state.pin,
        ),
      );
      emit(
        state.copyWith(
          applyStatus: ApplyStatus.applied,
          step: OnboardingStep.finish,
        ),
      );
    } on SetupException catch (e) {
      // Send the user back to the page that holds the offending field.
      final step = switch (e.field) {
        'username' || 'password' || 'full_name' => OnboardingStep.account,
        _ => state.step,
      };
      emit(
        state.copyWith(
          applyStatus: ApplyStatus.failed,
          step: step,
          errorMessage: () => e.message,
          errorField: () => e.field,
          usernameError: e.field == 'username' ? () => e.message : null,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          applyStatus: ApplyStatus.failed,
          errorMessage: () => 'Setup failed ($e)',
        ),
      );
    }
  }

  Future<void> finish() async {
    try {
      await _backend.finish();
    } catch (e) {
      emit(
        state.copyWith(
          applyStatus: ApplyStatus.failed,
          errorMessage: () => 'Could not finish setup ($e)',
        ),
      );
    }
  }
}
