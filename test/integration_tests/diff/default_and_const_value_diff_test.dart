import 'dart:convert';
import 'dart:io';

import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  group('default and constant value diffing', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'dart_apitool_default_const_test_',
      );
    });

    tearDown(() async {
      await tempDir.delete(recursive: true);
    });

    Future<PackageApi> analyzeSource(
      String packageName,
      String source, {
      required String dirName,
    }) async {
      final packageDir = Directory(p.join(tempDir.path, dirName));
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

    test(
      'extracts parameter default values and const field values and serializes them',
      () async {
        final api = await analyzeSource('sample_pkg', '''
const int topLevelConst = 42;
final int topLevelFinal = 42;

class Base {
  const Base({this.retries = 3});
  final int retries;
}

class Child extends Base {
  const Child({super.retries});
  static const String label = 'default';
  void run(int requiredParam, [int optionalPos = 1, String? nullableDefault]) {}
}
''', dirName: 'extract');

        final topConst = api.fieldDeclarations.singleWhere(
          (f) => f.name == 'topLevelConst',
        );
        expect(topConst.constantValue, '42');

        final topFinal = api.fieldDeclarations.singleWhere(
          (f) => f.name == 'topLevelFinal',
        );
        expect(topFinal.constantValue, isNull);

        final childClass = api.interfaceDeclarations.singleWhere(
          (i) => i.name == 'Child',
        );
        final labelField = childClass.fieldDeclarations.singleWhere(
          (f) => f.name == 'label',
        );
        expect(labelField.constantValue, "'default'");

        final childCtor = childClass.executableDeclarations.singleWhere(
          (e) => e.name == 'new',
        );
        expect(childCtor.parameters.single.defaultValue, '3');

        final runMethod = childClass.executableDeclarations.singleWhere(
          (e) => e.name == 'run',
        );
        expect(runMethod.parameters[0].defaultValue, isNull);
        expect(runMethod.parameters[1].defaultValue, '1');
        expect(runMethod.parameters[2].defaultValue, isNull);

        final json =
            jsonDecode(PackageApiStorage.packageApitoStorageJson(api)) as Map;
        final serializedFields =
            (json['packageApi'] as Map)['fieldDeclarations'] as List;
        final serializedTopConst =
            serializedFields.singleWhere(
                  (f) => (f as Map)['name'] == 'topLevelConst',
                )
                as Map;
        final serializedTopFinal =
            serializedFields.singleWhere(
                  (f) => (f as Map)['name'] == 'topLevelFinal',
                )
                as Map;
        expect(serializedTopConst['constantValue'], '42');
        expect(serializedTopFinal.containsKey('constantValue'), isFalse);
      },
    );

    test('detects parameter default value changes as breaking CE17', () async {
      final oldApi = await analyzeSource('param_diff', '''
void changedDefault({int count = 1}) {}
void removedDefault({String? name = 'abc'}) {}
void addedDefault({String? name}) {}
void madeOptional(int value) {}
''', dirName: 'v1');

      final newApi = await analyzeSource('param_diff', '''
void changedDefault({int count = 2}) {}
void removedDefault({String? name}) {}
void addedDefault({String? name = 'abc'}) {}
void madeOptional([int value = 10]) {}
''', dirName: 'v2');

      final diff = PackageApiDiffer().diff(oldApi: oldApi, newApi: newApi);

      Iterable<ApiChange> changesFor(String fnName) => diff.apiChanges.where(
        (c) => c.contextTrace.any((d) => d.name == fnName),
      );

      final changed = changesFor('changedDefault').toList();
      expect(changed, hasLength(1));
      expect(changed.single.changeCode, ApiChangeCode.ce17);
      expect(changed.single.isBreaking, isTrue);

      final removed = changesFor('removedDefault').toList();
      expect(removed, hasLength(1));
      expect(removed.single.changeCode, ApiChangeCode.ce17);
      expect(removed.single.isBreaking, isTrue);

      final added = changesFor('addedDefault').toList();
      expect(added, hasLength(1));
      expect(added.single.changeCode, ApiChangeCode.ce17);
      expect(added.single.isBreaking, isTrue);

      final madeOptional = changesFor('madeOptional').toList();
      expect(madeOptional, hasLength(1));
      expect(madeOptional.single.changeCode, ApiChangeCode.ce05);
      expect(madeOptional.single.isBreaking, isFalse);
    });

    test('detects const field value changes as CF09', () async {
      final oldApi = await analyzeSource('const_diff', '''
const int unchanged = 1;
const int modified = 1;
const int deconsted = 5;
final int promotedToConst = 10;
''', dirName: 'v1');

      final newApi = await analyzeSource('const_diff', '''
const int unchanged = 1;
const int modified = 2;
final int deconsted = 5;
const int promotedToConst = 10;
''', dirName: 'v2');

      final diff = PackageApiDiffer().diff(oldApi: oldApi, newApi: newApi);

      Iterable<ApiChange> changesFor(String fieldName) => diff.apiChanges.where(
        (c) => c.affectedDeclaration?.name == fieldName,
      );

      expect(changesFor('unchanged'), isEmpty);

      final modified = changesFor('modified').toList();
      expect(modified, hasLength(1));
      expect(modified.single.changeCode, ApiChangeCode.cf09);
      expect(modified.single.isBreaking, isTrue);

      final deconsted = changesFor('deconsted').toList();
      expect(deconsted, hasLength(1));
      expect(deconsted.single.changeCode, ApiChangeCode.cf09);
      expect(deconsted.single.isBreaking, isTrue);

      final promoted = changesFor('promotedToConst').toList();
      expect(promoted, hasLength(1));
      expect(promoted.single.changeCode, ApiChangeCode.cf09);
      expect(promoted.single.isBreaking, isFalse);
    });
  });
}
