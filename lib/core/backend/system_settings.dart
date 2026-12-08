import 'package:dbus/dbus.dart';

/// Applies the system settings as the person picks them, so the screens behind
/// the wizard already show the new time zone, language and keyboard layout.
///
/// Each change goes through systemd (timedated and localed) over D-Bus, which
/// validates the value itself. The setup account is allowed these actions by a
/// polkit rule; nothing here runs as root.
abstract class SystemSettings {
  Future<void> setTimezone(String timezone);
  Future<void> setLocale(String locale);
  Future<void> setKeymap(String layout);
}

class SystemdSettings implements SystemSettings {
  static const _timedateService = 'org.freedesktop.timedate1';
  static const _timedatePath = '/org/freedesktop/timedate1';
  static const _localeService = 'org.freedesktop.locale1';
  static const _localePath = '/org/freedesktop/locale1';

  @override
  Future<void> setTimezone(String timezone) => _call(
    _timedateService,
    _timedatePath,
    'org.freedesktop.timedate1',
    'SetTimezone',
    [DBusString(timezone), const DBusBoolean(false)],
  );

  @override
  Future<void> setLocale(String locale) => _call(
    _localeService,
    _localePath,
    'org.freedesktop.locale1',
    'SetLocale',
    [
      DBusArray.string(['LANG=$locale']),
      const DBusBoolean(false),
    ],
  );

  @override
  Future<void> setKeymap(String layout) => _call(
    _localeService,
    _localePath,
    'org.freedesktop.locale1',
    'SetX11Keymap',
    [
      DBusString(layout),
      const DBusString(''),
      const DBusString(''),
      const DBusString(''),
      const DBusBoolean(false),
      const DBusBoolean(false),
    ],
  );

  Future<void> _call(
    String service,
    String path,
    String interface,
    String method,
    List<DBusValue> values,
  ) async {
    final client = DBusClient.system();
    try {
      final object = DBusRemoteObject(
        client,
        name: service,
        path: DBusObjectPath(path),
      );
      await object.callMethod(interface, method, values);
    } finally {
      await client.close();
    }
  }
}
