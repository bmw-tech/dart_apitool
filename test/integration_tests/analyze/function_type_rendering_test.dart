import 'dart:io';

import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  group('function type rendering', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'dart_apitool_fn_type_test_',
      );
    });

    tearDown(() async {
      await tempDir.delete(recursive: true);
    });

    Future<PackageApi> analyzeSource(
      String packageName,
      String source, {
      String? dirName,
    }) async {
      final packageDir = Directory(
        p.join(tempDir.path, dirName ?? packageName),
      );
      final libDir = Directory(p.join(packageDir.path, 'lib'));
      await libDir.create(recursive: true);
      await File(p.join(packageDir.path, 'pubspec.yaml')).writeAsString('''
name: $packageName
version: 1.0.0
environment:
  sdk: ^3.12.0
''');
      await File(
        p.join(libDir.path, '$packageName.dart'),
      ).writeAsString(source);
      return PackageApiAnalyzer(packagePath: packageDir.path).analyzePrepared();
    }

    test('preserves named parameter names and type parameter bounds', () async {
      final packageApi = await analyzeSource('fn_types', '''
typedef PositionalCallback = void Function(int x, [String? y]);
typedef NamedCallback = void Function({required String z, int? a});
typedef GenericCallback =
    T Function<T extends num, U>(T value, {required U label});
''');

      String aliasedType(String name) => packageApi.typeAliasDeclarations
          .singleWhere((declaration) => declaration.name == name)
          .aliasedTypeName;

      expect(
        aliasedType('PositionalCallback'),
        'void Function(int, [String?])',
      );
      expect(
        aliasedType('NamedCallback'),
        'void Function({int? a, required String z})',
      );
      expect(
        aliasedType('GenericCallback'),
        'T Function<T extends num, U>(T, {required U label})',
      );
    });

    test('detects renaming a named parameter on a function type', () async {
      final oldApi = await analyzeSource('fn_diff', '''
void run(void Function({int count}) callback) {}
''', dirName: 'v1');
      final newApi = await analyzeSource('fn_diff', '''
void run(void Function({int total}) callback) {}
''', dirName: 'v2');

      final diff = PackageApiDiffer().diff(oldApi: oldApi, newApi: newApi);
      expect(diff.apiChanges.where((change) => change.isBreaking), isNotEmpty);
    });
  });
}
