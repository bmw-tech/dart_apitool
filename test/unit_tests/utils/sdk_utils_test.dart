import 'dart:io';

import 'package:dart_apitool/src/utils/sdk_utils.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

Directory _createFakeSdk(Directory parent, String name) {
  final sdkDir = Directory(p.join(parent.path, name))
    ..createSync(recursive: true);
  final binDir = Directory(p.join(sdkDir.path, 'bin'))..createSync();
  final libDir = Directory(p.join(sdkDir.path, 'lib'))..createSync();
  File(p.join(libDir.path, 'libraries.json')).writeAsStringSync('{}');
  File(p.join(sdkDir.path, 'version')).writeAsStringSync('3.10.0');
  File(
    p.join(binDir.path, Platform.isWindows ? 'dart.exe' : 'dart'),
  ).writeAsStringSync('');
  return sdkDir;
}

void main() {
  group('sdk_utils', () {
    late Directory tempDir;

    setUp(() {
      final rawTemp = Directory.systemTemp.createTempSync(
        'dart_apitool_sdk_test_',
      );
      tempDir = Directory(rawTemp.resolveSymbolicLinksSync());
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('isValidDartSdkPath rejects invalid directories', () {
      expect(isValidDartSdkPath(''), isFalse);
      expect(isValidDartSdkPath(tempDir.path), isFalse);
    });

    test('prefers active JIT resolvedExecutable over DART_ROOT', () {
      final envSdk = _createFakeSdk(tempDir, 'env_sdk');
      final exeSdk = _createFakeSdk(tempDir, 'exe_sdk');
      final dartExe = p.join(
        exeSdk.path,
        'bin',
        Platform.isWindows ? 'dart.exe' : 'dart',
      );

      final sdkPath = findDartSdkPath(
        environment: {'DART_ROOT': envSdk.path},
        resolvedExecutable: dartExe,
      );

      expect(sdkPath, equals(p.normalize(p.absolute(exeSdk.path))));
      expect(
        findDartExecutablePath(
          environment: {'DART_ROOT': envSdk.path},
          resolvedExecutable: dartExe,
        ),
        equals(p.normalize(p.absolute(dartExe))),
      );
    });

    test('uses DART_ROOT over PATH when running as standalone AOT binary', () {
      final envSdk = _createFakeSdk(tempDir, 'env_sdk');
      final pathSdk = _createFakeSdk(tempDir, 'path_sdk');
      final aotBinary = p.join(tempDir.path, 'bundle', 'bin', 'dart-apitool');

      final sdkPath = findDartSdkPath(
        environment: {
          'DART_ROOT': envSdk.path,
          'PATH': p.join(pathSdk.path, 'bin'),
        },
        resolvedExecutable: aotBinary,
      );

      expect(sdkPath, equals(p.normalize(p.absolute(envSdk.path))));
    });

    test('returns JIT dev-build dart executable even without SDK layout', () {
      final devBuildDir = Directory(p.join(tempDir.path, 'out', 'ReleaseX64'))
        ..createSync(recursive: true);
      final devDartExe = p.join(
        devBuildDir.path,
        Platform.isWindows ? 'dart.exe' : 'dart',
      );
      File(devDartExe).writeAsStringSync('');

      expect(
        findDartExecutablePath(
          environment: const {},
          resolvedExecutable: devDartExe,
        ),
        equals(p.normalize(p.absolute(devDartExe))),
      );
    });

    test('resolves via resolvedExecutable in JIT mode', () {
      final exeSdk = _createFakeSdk(tempDir, 'jit_sdk');
      final dartExe = p.join(
        exeSdk.path,
        'bin',
        Platform.isWindows ? 'dart.exe' : 'dart',
      );

      expect(
        findDartSdkPath(environment: const {}, resolvedExecutable: dartExe),
        equals(p.normalize(p.absolute(exeSdk.path))),
      );
      expect(
        findDartExecutablePath(
          environment: const {},
          resolvedExecutable: dartExe,
        ),
        equals(p.normalize(p.absolute(dartExe))),
      );
    });

    test('falls back to PATH when running as standalone AOT binary', () {
      final pathSdk = _createFakeSdk(tempDir, 'path_sdk');
      final pathBinDir = p.join(pathSdk.path, 'bin');
      final aotBinary = p.join(tempDir.path, 'bundle', 'bin', 'dart-apitool');

      final env = {'PATH': pathBinDir};

      expect(
        findDartSdkPath(environment: env, resolvedExecutable: aotBinary),
        equals(p.normalize(p.absolute(pathSdk.path))),
      );
      expect(
        findDartExecutablePath(environment: env, resolvedExecutable: aotBinary),
        equals(
          p.normalize(
            p.absolute(
              p.join(pathBinDir, Platform.isWindows ? 'dart.exe' : 'dart'),
            ),
          ),
        ),
      );
    });

    test('resolves Flutter wrapper dart on PATH to cached dart-sdk', () {
      final flutterRoot = Directory(p.join(tempDir.path, 'flutter'))
        ..createSync(recursive: true);
      final flutterBinDir = Directory(p.join(flutterRoot.path, 'bin'))
        ..createSync();
      File(
        p.join(flutterBinDir.path, Platform.isWindows ? 'dart.exe' : 'dart'),
      ).writeAsStringSync('');
      final cachedSdk = _createFakeSdk(
        Directory(p.join(flutterBinDir.path, 'cache')),
        'dart-sdk',
      );

      final aotBinary = p.join(tempDir.path, 'bundle', 'bin', 'dart-apitool');
      final env = {'PATH': flutterBinDir.path};

      expect(
        findDartSdkPath(environment: env, resolvedExecutable: aotBinary),
        equals(p.normalize(p.absolute(cachedSdk.path))),
      );
    });

    test('falls back to FLUTTER_ROOT when PATH does not contain dart', () {
      final flutterRoot = Directory(p.join(tempDir.path, 'flutter_env'))
        ..createSync(recursive: true);
      final cachedSdk = _createFakeSdk(
        Directory(p.join(flutterRoot.path, 'bin', 'cache')),
        'dart-sdk',
      );
      final aotBinary = p.join(tempDir.path, 'bundle', 'bin', 'dart-apitool');

      expect(
        findDartSdkPath(
          environment: {'FLUTTER_ROOT': flutterRoot.path},
          resolvedExecutable: aotBinary,
        ),
        equals(p.normalize(p.absolute(cachedSdk.path))),
      );
    });
  });
}
