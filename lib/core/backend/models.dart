import 'package:equatable/equatable.dart';

/// A choosable entry (locale or keyboard layout).
class Option extends Equatable {
  const Option(this.id, this.label);

  final String id;
  final String label;

  @override
  List<Object?> get props => [id, label];
}

/// Everything the wizard can offer, as reported by the system helper, plus the
/// values currently configured so the screens can preselect them.
class SetupLists extends Equatable {
  const SetupLists({
    required this.locales,
    required this.keymaps,
    required this.timezones,
    required this.currentLocale,
    required this.currentKeymap,
    required this.currentTimezone,
  });

  final List<Option> locales;
  final List<Option> keymaps;
  final List<String> timezones;
  final String currentLocale;
  final String currentKeymap;
  final String currentTimezone;

  @override
  List<Object?> get props => [
    locales,
    keymaps,
    timezones,
    currentLocale,
    currentKeymap,
    currentTimezone,
  ];
}

/// Everything collected by the wizard, applied in one step at the end.
class SetupRequest extends Equatable {
  const SetupRequest({
    required this.locale,
    required this.keymap,
    required this.timezone,
    required this.fullName,
    required this.username,
    required this.password,
    this.pin,
  });

  final String locale;
  final String keymap;
  final String timezone;
  final String fullName;
  final String username;
  final String password;

  /// Optional four-digit lock screen PIN.
  final String? pin;

  Map<String, Object?> toJson() => {
    'locale': locale,
    'keymap': keymap,
    'timezone': timezone,
    'full_name': fullName,
    'username': username,
    'password': password,
    if (pin != null) 'pin': pin,
  };

  @override
  List<Object?> get props => [
    locale,
    keymap,
    timezone,
    fullName,
    username,
    password,
    pin,
  ];
}

/// A refusal from the helper. [field] names the form field to blame, when it
/// is one (`username`, `password`, `pin`).
class SetupException implements Exception {
  const SetupException(this.message, {this.field});

  final String message;
  final String? field;

  @override
  String toString() => 'SetupException(${field ?? '-'}): $message';
}
