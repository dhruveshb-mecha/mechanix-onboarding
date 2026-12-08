import 'package:dbus/dbus.dart';

import 'models.dart';

/// Creates the local account the wizard was filled in for. Done through
/// AccountsService (the standard way on Fedora), which authorises the setup
/// account with a polkit rule; the password and PIN are set afterwards by the
/// helper, so they never travel over D-Bus.
abstract class AccountCreator {
  /// Throws [SetupException] if the account could not be created.
  Future<void> createUser({
    required String name,
    required String fullName,
    required bool administrator,
  });
}

class AccountsServiceCreator implements AccountCreator {
  static const _service = 'org.freedesktop.Accounts';
  static const _path = '/org/freedesktop/Accounts';
  static const _interface = 'org.freedesktop.Accounts';

  @override
  Future<void> createUser({
    required String name,
    required String fullName,
    required bool administrator,
  }) async {
    final client = DBusClient.system();
    try {
      final object = DBusRemoteObject(
        client,
        name: _service,
        path: DBusObjectPath(_path),
      );
      // accountType: 1 = administrator (wheel on Fedora), 0 = standard.
      await object.callMethod(_interface, 'CreateUser', [
        DBusString(name),
        DBusString(fullName),
        DBusInt32(administrator ? 1 : 0),
      ]);
    } on Exception {
      throw const SetupException('Could not create the account');
    } finally {
      await client.close();
    }
  }
}
