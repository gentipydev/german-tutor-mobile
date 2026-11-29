import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/auth_service.dart';

void main() {
  group('firstNameOf (as the backend reads it)', () {
    test('the first word of full_name, else of name', () {
      expect(AuthService.firstNameOf({'full_name': 'Ada Lovelace'}), 'Ada');
      expect(AuthService.firstNameOf({'name': '  Grace   Hopper '}), 'Grace');
      expect(
        AuthService.firstNameOf({'full_name': 'Ada', 'name': 'Other'}),
        'Ada',
      );
    });

    test('no usable name gives null', () {
      expect(AuthService.firstNameOf(null), isNull);
      expect(AuthService.firstNameOf({}), isNull);
      expect(AuthService.firstNameOf({'full_name': '   '}), isNull);
      expect(AuthService.firstNameOf({'full_name': 42}), isNull);
    });

    test('at most 60 characters', () {
      expect(AuthService.firstNameOf({'full_name': 'x' * 80}), 'x' * 60);
    });
  });
}
