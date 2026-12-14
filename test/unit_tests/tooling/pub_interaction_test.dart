import 'package:dart_apitool/src/errors/run_dart_error.dart';
import 'package:dart_apitool/src/tooling/pub_interaction.dart';
import 'package:pubspec_parse/pubspec_parse.dart';
import 'package:test/test.dart';

void main() {
  group('PubInteraction.isVersionSolvingFailure', () {
    test('returns true for pub version solving failures', () {
      expect(
        PubInteraction.isVersionSolvingFailure(
          RunDartError(
            'Exception: Because temp_package depends on foo ^1.0.0 which '
            'requires SDK version >=2.10.0 <3.0.0, version solving failed.',
            exitCode: 1,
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
            exitCode: 69,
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

    test('returns false for unavailable packages', () {
      expect(
        PubInteraction.isVersionSolvingFailure(
          RunDartError(
            'Exception: Because temp_package depends on foo any which '
            "doesn't exist (could not find package foo at https://pub.dev), "
            'version solving failed.',
            exitCode: 69,
          ),
        ),
        isFalse,
      );
    });

    test('returns false without an exit code', () {
      expect(
        PubInteraction.isVersionSolvingFailure(
          RunDartError('version solving failed.'),
        ),
        isFalse,
      );
    });
  });

  group('PubInteraction.combinedFallbackError', () {
    test('reports the strict and the retry error', () {
      final error = PubInteraction.combinedFallbackError(
        RunDartError('strict failure', exitCode: 1),
        RunDartError('retry failure', exitCode: 65),
      );
      expect(error.message, contains('strict failure'));
      expect(error.message, contains('retry failure'));
      expect(
        error.message.indexOf('strict failure'),
        lessThan(error.message.indexOf('retry failure')),
      );
      expect(error.exitCode, 65);
    });
  });

  group('PubInteraction.tempPackagePubspec', () {
    Pubspec parse({required bool isFlutter}) => Pubspec.parse(
      PubInteraction.tempPackagePubspec(
        packageName: 'dio',
        packagePath: '/packages/dio',
        isFlutter: isFlutter,
      ),
    );

    test('overrides the package with its path', () {
      final pubspec = parse(isFlutter: false);
      for (final dependencies in [
        pubspec.dependencies,
        pubspec.dependencyOverrides,
      ]) {
        expect(
          dependencies['dio'],
          isA<PathDependency>().having((d) => d.path, 'path', '/packages/dio'),
        );
      }
      expect(pubspec.dependencies, isNot(contains('flutter')));
    });

    test('depends on Flutter for Flutter packages', () {
      expect(
        parse(isFlutter: true).dependencies['flutter'],
        isA<SdkDependency>(),
      );
    });
  });
}
