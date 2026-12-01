import 'dart:convert';
import 'dart:io';

import 'package:dart_apitool/src/tooling/dart_interaction.dart';
import 'package:dart_apitool/src/utils/stdout_session.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

void main() {
  group('transferPackageConfig', () {
    late Directory sandbox;

    setUp(() async {
      sandbox = await Directory.systemTemp.createTemp();
    });

    tearDown(() async {
      await sandbox.delete(recursive: true);
    });

    test('points the root package to the target if both share a parent '
        'directory', () async {
      final fromPackage = path.join(sandbox.path, 'source', 'package_a');
      final toPackage = path.join(sandbox.path, 'target');
      await Directory(toPackage).create(recursive: true);
      final packageConfigFile = File(
        path.join(fromPackage, '.dart_tool', 'package_config.json'),
      );
      await packageConfigFile.create(recursive: true);
      await packageConfigFile.writeAsString(
        jsonEncode({
          'configVersion': 2,
          'packages': [
            {
              'name': 'package_a',
              'rootUri': '../',
              'packageUri': 'lib/',
              'languageVersion': '3.4',
            },
          ],
        }),
      );

      await DartInteraction.transferPackageConfig(
        fromPackage: fromPackage,
        toPackage: toPackage,
        stdoutSession: StdoutSession(),
      );

      final transferredConfig =
          jsonDecode(
                await File(
                  path.join(toPackage, '.dart_tool', 'package_config.json'),
                ).readAsString(),
              )
              as Map<String, dynamic>;
      final rootUri = Uri.parse(
        (transferredConfig['packages'] as List).single['rootUri'] as String,
      );
      expect(path.equals(rootUri.toFilePath(), toPackage), isTrue);
    });
  });
}
