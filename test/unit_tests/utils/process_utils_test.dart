import 'dart:io';

import 'package:dart_apitool/src/utils/process_utils.dart';
import 'package:test/test.dart';

void main() {
  group('ProcessUtils.runSubProcess', () {
    test('reports exit code and stderr of failed processes', () async {
      await expectLater(
        ProcessUtils.runSubProcess(
          Platform.resolvedExecutable,
          args: ['--version-that-does-not-exist'],
        ),
        throwsA(
          isA<SubProcessException>()
              .having((e) => e.exitCode, 'exitCode', isNot(0))
              .having(
                (e) => e.toString(),
                'toString',
                allOf(startsWith('Exception: '), contains(', exit code: ')),
              ),
        ),
      );
    });
  });
}
