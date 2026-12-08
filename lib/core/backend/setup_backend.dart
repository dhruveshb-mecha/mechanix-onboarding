import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'account_creator.dart';
import 'models.dart';

/// Talks to the privileged first-boot helper. The UI itself never runs as
/// root: it only sends the collected answers to the helper, which creates the
/// account and applies the system settings.
abstract class SetupBackend {
  Future<SetupLists> loadLists();

  /// Throws [SetupException] (with `field: 'username'`) if the name is taken,
  /// reserved or malformed.
  Future<void> checkUsername(String username);

  /// Throws [SetupException] (with `field: 'password'`) if the system's
  /// password checker refuses the password.
  Future<void> checkPassword(String username, String password);

  /// Creates the account, sets its password and PIN, and applies locale,
  /// keyboard and time zone.
  Future<void> apply(SetupRequest request);

  /// Marks setup complete and reboots into the new account.
  Future<void> finish();
}

/// JSON-lines over the helper's Unix socket
/// (`mechanix-onboarding-helper.socket`).
class SocketSetupBackend implements SetupBackend {
  SocketSetupBackend({
    this.path = '/run/mechanix-onboarding/helper.sock',
    this.timeout = const Duration(seconds: 90),
    AccountCreator? accounts,
  }) : _accounts = accounts ?? AccountsServiceCreator();

  final String path;
  final Duration timeout;
  final AccountCreator _accounts;

  Future<Map<String, dynamic>> _call(Map<String, Object?> request) async {
    final socket = await Socket.connect(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
    ).timeout(const Duration(seconds: 10));
    try {
      socket.add(utf8.encode('${jsonEncode(request)}\n'));
      await socket.flush();
      final line = await socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(timeout);
      final reply = jsonDecode(line) as Map<String, dynamic>;
      if (reply['ok'] != true) {
        throw SetupException(
          (reply['error'] as String?) ?? 'Setup failed',
          field: reply['field'] as String?,
        );
      }
      return reply;
    } on StateError {
      throw const SetupException('The setup service closed the connection');
    } finally {
      socket.destroy();
    }
  }

  @override
  Future<SetupLists> loadLists() async {
    final reply = await _call({'action': 'lists'});
    List<Option> options(String key) => [
      for (final e in (reply[key] as List<dynamic>))
        Option(
          (e as Map<String, dynamic>)['id'] as String,
          e['label'] as String,
        ),
    ];
    final current = reply['current'] as Map<String, dynamic>;
    return SetupLists(
      locales: options('locales'),
      keymaps: options('keymaps'),
      timezones: (reply['timezones'] as List<dynamic>).cast<String>(),
      currentLocale: current['locale'] as String,
      currentKeymap: current['keymap'] as String,
      currentTimezone: current['timezone'] as String,
    );
  }

  @override
  Future<void> checkUsername(String username) async {
    await _call({'action': 'check-username', 'username': username});
  }

  @override
  Future<void> checkPassword(String username, String password) async {
    await _call({
      'action': 'check-password',
      'username': username,
      'password': password,
    });
  }

  @override
  Future<void> apply(SetupRequest request) async {
    // 1. The helper checks the name and remembers it, so an interrupted
    //    setup can be retried with the same name.
    await _call({'action': 'reserve', 'username': request.username});
    // 2. AccountsService creates the account.
    try {
      await _accounts.createUser(
        name: request.username,
        fullName: request.fullName,
        administrator: true,
      );
    } on SetupException {
      await _discardQuietly();
      rethrow;
    }
    // 3. The helper sets the password, PIN and settings on that account. If
    //    this step fails, the helper removes the account again.
    await _call({'action': 'apply', ...request.toJson()});
  }

  Future<void> _discardQuietly() async {
    try {
      await _call({'action': 'discard'});
    } on Object {
      // Nothing more to do: the next setup run replaces the reserved name.
    }
  }

  @override
  Future<void> finish() async {
    await _call({'action': 'finish'});
  }
}

/// In-memory stand-in for design work and tests; nothing is changed on the
/// system. Enabled with `MECHANIX_ONBOARDING_FAKE=1`.
class FakeSetupBackend implements SetupBackend {
  FakeSetupBackend({this.delay = const Duration(milliseconds: 600)});

  final Duration delay;
  final List<SetupRequest> applied = [];
  bool finished = false;

  static const _taken = {'root', 'admin', 'jack'};

  @override
  Future<SetupLists> loadLists() async {
    await Future<void>.delayed(delay);
    return const SetupLists(
      locales: [
        Option('en_US.UTF-8', 'English (United States)'),
        Option('en_IN.UTF-8', 'English (India)'),
        Option('en_GB.UTF-8', 'English (United Kingdom)'),
      ],
      keymaps: [
        Option('us', 'English (US)'),
        Option('in', 'English (India)'),
        Option('gb', 'English (UK)'),
        Option('de', 'German'),
        Option('fr', 'French'),
      ],
      timezones: [
        'Africa/Cairo',
        'America/New_York',
        'Asia/Kolkata',
        'Asia/Tokyo',
        'Europe/Berlin',
        'Europe/London',
        'UTC',
      ],
      currentLocale: 'en_IN.UTF-8',
      currentKeymap: 'us',
      currentTimezone: 'Asia/Kolkata',
    );
  }

  @override
  Future<void> checkUsername(String username) async {
    await Future<void>.delayed(delay);
    if (_taken.contains(username)) {
      throw const SetupException(
        'That username is already in use',
        field: 'username',
      );
    }
  }

  @override
  Future<void> checkPassword(String username, String password) async {
    await Future<void>.delayed(delay);
    // Stand-in for libpwquality; the device uses the real checker.
    if (password.length < 6) {
      throw const SetupException(
        'Use at least 6 characters',
        field: 'password',
      );
    }
  }

  @override
  Future<void> apply(SetupRequest request) async {
    await Future<void>.delayed(delay * 2);
    applied.add(request);
  }

  @override
  Future<void> finish() async {
    await Future<void>.delayed(delay);
    finished = true;
  }
}
