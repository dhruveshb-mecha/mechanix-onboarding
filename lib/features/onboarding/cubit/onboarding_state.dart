import 'package:equatable/equatable.dart';

import '../../../core/backend/models.dart';

/// Wizard pages, in order. Follows the standard distribution first-boot flow
/// (Fedora's initial setup): language, keyboard, time zone, then the account.
enum OnboardingStep { welcome, keyboard, timezone, account, pin, finish }

enum LoadStatus { loading, ready, failed }

enum ApplyStatus { idle, applying, applied, failed }

class OnboardingState extends Equatable {
  const OnboardingState({
    this.step = OnboardingStep.welcome,
    this.loadStatus = LoadStatus.loading,
    this.lists,
    this.locale = '',
    this.keymap = '',
    this.timezone = '',
    this.fullName = '',
    this.username = '',
    this.usernameEdited = false,
    this.usernameError,
    this.password = '',
    this.passwordError,
    this.passwordConfirmation = '',
    this.pin = '',
    this.pinConfirmation = '',
    this.applyStatus = ApplyStatus.idle,
    this.errorMessage,
    this.errorField,
  });

  final OnboardingStep step;
  final LoadStatus loadStatus;
  final SetupLists? lists;

  final String locale;
  final String keymap;
  final String timezone;

  final String fullName;
  final String username;

  /// Once the user types in the username box we stop deriving it from the name.
  final bool usernameEdited;

  /// Set when the helper rejected the name (taken, reserved).
  final String? usernameError;
  final String password;

  /// Set when the system's password checker rejected the password.
  final String? passwordError;
  final String passwordConfirmation;
  final String pin;
  final String pinConfirmation;

  final ApplyStatus applyStatus;
  final String? errorMessage;
  final String? errorField;

  OnboardingState copyWith({
    OnboardingStep? step,
    LoadStatus? loadStatus,
    SetupLists? lists,
    String? locale,
    String? keymap,
    String? timezone,
    String? fullName,
    String? username,
    bool? usernameEdited,
    String? Function()? usernameError,
    String? password,
    String? Function()? passwordError,
    String? passwordConfirmation,
    String? pin,
    String? pinConfirmation,
    ApplyStatus? applyStatus,
    String? Function()? errorMessage,
    String? Function()? errorField,
  }) {
    return OnboardingState(
      step: step ?? this.step,
      loadStatus: loadStatus ?? this.loadStatus,
      lists: lists ?? this.lists,
      locale: locale ?? this.locale,
      keymap: keymap ?? this.keymap,
      timezone: timezone ?? this.timezone,
      fullName: fullName ?? this.fullName,
      username: username ?? this.username,
      usernameEdited: usernameEdited ?? this.usernameEdited,
      usernameError: usernameError != null
          ? usernameError()
          : this.usernameError,
      password: password ?? this.password,
      passwordError: passwordError != null
          ? passwordError()
          : this.passwordError,
      passwordConfirmation: passwordConfirmation ?? this.passwordConfirmation,
      pin: pin ?? this.pin,
      pinConfirmation: pinConfirmation ?? this.pinConfirmation,
      applyStatus: applyStatus ?? this.applyStatus,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      errorField: errorField != null ? errorField() : this.errorField,
    );
  }

  @override
  List<Object?> get props => [
    step,
    loadStatus,
    lists,
    locale,
    keymap,
    timezone,
    fullName,
    username,
    usernameEdited,
    usernameError,
    password,
    passwordError,
    passwordConfirmation,
    pin,
    pinConfirmation,
    applyStatus,
    errorMessage,
    errorField,
  ];
}
