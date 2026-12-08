import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_onboarding/features/onboarding/validators.dart';

void main() {
  group('username', () {
    test('accepts typical names', () {
      for (final n in ['ada', 'ada_l', 'a-b', '_svc', 'user42']) {
        expect(Validators.username(n), isNull, reason: n);
      }
    });

    test('rejects malformed names', () {
      for (final n in ['', 'Ada', '1ada', 'a b', 'a:b', 'ada!', 'é', 'a' * 33]) {
        expect(Validators.username(n), isNotNull, reason: n);
      }
    });

    test('rejects reserved names', () {
      for (final n in ['root', 'greetd', 'mechanix-setup', 'sshd']) {
        expect(Validators.username(n), isNotNull, reason: n);
      }
    });

    test('suggests a username from the full name', () {
      expect(Validators.suggestUsername('Ada Lovelace'), 'ada');
      expect(Validators.suggestUsername('  Zoë Q  '), 'zo');
      expect(Validators.suggestUsername('42 Things'), 'u42');
      expect(Validators.suggestUsername('   '), '');
    });
  });

  group('password', () {
    test('is not judged for strength here; the system checker decides', () {
      expect(Validators.password('12345', username: 'ada'), isNull);
      expect(Validators.password('', username: 'ada'), isNotNull);
    });

    test('must differ from the username', () {
      expect(Validators.password('adalovelace', username: 'adalovelace'), isNotNull);
    });

    test('confirmation must match', () {
      expect(Validators.passwordConfirmation('abc123', 'abc124'), isNotNull);
      expect(Validators.passwordConfirmation('abc123', 'abc123'), isNull);
    });
  });

  group('pin', () {
    test('is exactly four digits', () {
      expect(Validators.pin('1234'), isNull);
      for (final p in ['', '123', '12345', 'abcd', '12a4']) {
        expect(Validators.pin(p), isNotNull, reason: p);
      }
    });
  });

  test('full name', () {
    expect(Validators.fullName(''), isNotNull);
    expect(Validators.fullName('Ada Lovelace'), isNull);
    expect(Validators.fullName('a:b'), isNotNull);
  });
}
