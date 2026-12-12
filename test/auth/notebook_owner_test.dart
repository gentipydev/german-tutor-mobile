import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/auth_gate.dart';

void main() {
  test('the notebook shows only to the learner whose it is', () {
    expect(
      AuthGate.showsNotebook(open: true, owner: 'mia', user: 'mia'),
      isTrue,
    );
    // Closed; or signed out; or someone else signed in since it was loaded.
    expect(
      AuthGate.showsNotebook(open: false, owner: 'mia', user: 'mia'),
      isFalse,
    );
    expect(
      AuthGate.showsNotebook(open: true, owner: 'mia', user: null),
      isFalse,
    );
    expect(
      AuthGate.showsNotebook(open: true, owner: 'mia', user: 'jan'),
      isFalse,
    );
    expect(
      AuthGate.showsNotebook(open: true, owner: null, user: 'mia'),
      isFalse,
    );
  });
}
