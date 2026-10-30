import 'package:flutter_test/flutter_test.dart';
import 'package:virtual_bank_app/core/validation/validators.dart';

void main() {
  group('email', () {
    test('accepts a normal address', () => expect(Validators.email('a@b.co'), isNull));
    test('rejects empty and malformed', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('nope'), isNotNull);
      expect(Validators.email('a@b'), isNotNull);
    });
  });

  group('mobile', () {
    test('accepts E.164', () => expect(Validators.mobile('+263782000002'), isNull));
    test('rejects local format', () => expect(Validators.mobile('0782000002'), isNotNull));
  });

  group('newPassword', () {
    test('accepts letter + digit, 8+ chars', () => expect(Validators.newPassword('Passw0rdX'), isNull));
    test('rejects short, no digit, no letter', () {
      expect(Validators.newPassword('Ab1'), isNotNull);
      expect(Validators.newPassword('onlyletters'), isNotNull);
      expect(Validators.newPassword('12345678'), isNotNull);
    });
  });

  test('confirmPassword compares', () {
    expect(Validators.confirmPassword('x', 'x'), isNull);
    expect(Validators.confirmPassword('x', 'y'), isNotNull);
  });

  test('sixDigitCode', () {
    expect(Validators.sixDigitCode('123456'), isNull);
    expect(Validators.sixDigitCode('12345'), isNotNull);
    expect(Validators.sixDigitCode('12345a'), isNotNull);
  });

  test('extractToken handles bare token and full link', () {
    expect(Validators.extractToken(' abc '), 'abc');
    expect(Validators.extractToken('http://localhost:8080/api/v1/auth/verify-email?token=xyz'), 'xyz');
  });
}
