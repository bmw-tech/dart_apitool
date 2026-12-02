import 'package:dart_apitool/src/errors/run_dart_error.dart';
import 'package:dart_apitool/src/tooling/pub_interaction.dart';
import 'package:test/test.dart';

void main() {
  group('PubInteraction.isVersionSolvingFailure', () {
    test('returns true for pub version solving failures', () {
      expect(
        PubInteraction.isVersionSolvingFailure(
          RunDartError(
            'Exception: Because temp_package depends on foo ^1.0.0 which '
            'requires SDK version >=2.10.0 <3.0.0, version solving failed.',
          ),
        ),
        isTrue,
      );
    });

    test('returns false for network errors', () {
      expect(
        PubInteraction.isVersionSolvingFailure(
          RunDartError(
            'Exception: Got socket error trying to find package foo at '
            'https://pub.dev.',
          ),
        ),
        isFalse,
      );
    });

    test('returns false for SDK or executable failures', () {
      expect(
        PubInteraction.isVersionSolvingFailure(
          RunDartError(
            'ProcessException: No such file or directory\n  Command: flutter',
          ),
        ),
        isFalse,
      );
    });
  });
}
