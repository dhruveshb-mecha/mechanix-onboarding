/// Input rules. The helper enforces the same rules again on its side, since it
/// is the one that must not trust the UI; these exist for immediate feedback.
class Validators {
  static final RegExp _username = RegExp(r'^[a-z_][a-z0-9_-]{0,31}$');
  static final RegExp _pin = RegExp(r'^[0-9]{4}$');

  /// Names that would collide with system accounts or special logins.
  static const Set<String> reservedUsernames = {
    'root',
    'greetd',
    'mechanix-setup',
    'nobody',
    'daemon',
    'bin',
    'sys',
    'sshd',
    'admin',
    'wheel',
  };

  /// Returns an error message, or `null` if [username] is acceptable.
  static String? username(String username) {
    if (username.isEmpty) return 'Choose a username';
    if (!_username.hasMatch(username)) {
      return 'Use lowercase letters, digits, "-" or "_", starting with a letter';
    }
    if (reservedUsernames.contains(username)) {
      return 'That username is reserved';
    }
    return null;
  }

  static String? fullName(String name) {
    if (name.trim().isEmpty) return 'Enter your name';
    if (name.contains(':') || name.contains('\n') || name.length > 100) {
      return 'That name can’t be used';
    }
    return null;
  }

  /// Only the rules the form can know. How strong the password is comes from
  /// the system's password checker (libpwquality), through the helper.
  static String? password(String password, {required String username}) {
    if (password.isEmpty) return 'Enter a password';
    if (username.isNotEmpty && password == username) {
      return 'The password can’t be the same as the username';
    }
    return null;
  }

  static String? passwordConfirmation(String password, String confirmation) {
    if (confirmation != password) return 'The passwords don’t match';
    return null;
  }

  static String? pin(String pin) {
    if (!_pin.hasMatch(pin)) return 'The PIN is exactly four digits';
    return null;
  }

  /// Derives a username from a display name the way GNOME's setup does:
  /// "Ada Lovelace" becomes "ada".
  static String suggestUsername(String fullName) {
    final first = fullName.trim().toLowerCase().split(RegExp(r'\s+')).first;
    final cleaned = first.replaceAll(RegExp(r'[^a-z0-9_-]'), '');
    if (cleaned.isEmpty) return '';
    return RegExp(r'^[a-z_]').hasMatch(cleaned) ? cleaned : 'u$cleaned';
  }
}
