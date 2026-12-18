import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_desk_flutter/logic/auth_provider.dart';

void main() {
  group('isNativeHandoffState', () {
    test('Android intent handoff state is native', () {
      expect(AuthProvider.isNativeHandoffState('native:abc123'), isTrue);
    });

    test('Windows loopback handoff state is native (build 58 regression)',
        () {
      // The pending state is saved in the desktop app, not in the
      // browser receiving the Google callback. If this returns false,
      // the web callback rejects desktop login as state_mismatch and
      // never redirects to the loopback receiver.
      expect(
        AuthProvider.isNativeHandoffState('native-win:54321:abc123'),
        isTrue,
      );
    });

    test('plain web state is not native', () {
      expect(AuthProvider.isNativeHandoffState('abc123'), isFalse);
      expect(AuthProvider.isNativeHandoffState(''), isFalse);
      expect(AuthProvider.isNativeHandoffState(null), isFalse);
      expect(AuthProvider.isNativeHandoffState('nativewin:1:x'), isFalse);
    });
  });
}
