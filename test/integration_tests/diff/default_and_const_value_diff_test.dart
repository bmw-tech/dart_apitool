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
      bool dependsOnMeta = false,
    }) async {
      final packageDir = Directory(p.join(tempDir.path, dirName));
      final libDir = Directory(p.join(packageDir.path, 'lib'));
      await libDir.create(recursive: true);
      await File(p.join(packageDir.path, 'pubspec.yaml')).writeAsString('''
name: $packageName
version: 1.0.0
environment:
  sdk: ^3.12.0
${dependsOnMeta ? 'dependencies:\n  meta: ^1.8.0\n' : ''}''');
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

    test(
      'detects parameter default value changes as non-breaking CE17',
      () async {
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
        expect(changed.single.isBreaking, isFalse);
        expect(changed.single.type, ApiChangeType.changeCompatibleMinor);

        final removed = changesFor('removedDefault').toList();
        expect(removed, hasLength(1));
        expect(removed.single.changeCode, ApiChangeCode.ce17);
        expect(
          removed.single.changeDescription,
          contains("'abc' -> <none or not representable>"),
        );
        expect(removed.single.isBreaking, isFalse);
        expect(removed.single.type, ApiChangeType.changeCompatibleMinor);

        final added = changesFor('addedDefault').toList();
        expect(added, hasLength(1));
        expect(added.single.changeCode, ApiChangeCode.ce17);
        expect(added.single.isBreaking, isFalse);
        expect(added.single.type, ApiChangeType.changeCompatibleMinor);

        final madeOptional = changesFor('madeOptional').toList();
        expect(madeOptional, hasLength(1));
        expect(madeOptional.single.changeCode, ApiChangeCode.ce05);
        expect(madeOptional.single.isBreaking, isFalse);
      },
    );

    test(
      'detects const field value changes as CF09 and const modifier changes as CF10',
      () async {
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

        Iterable<ApiChange> changesFor(String fieldName) => diff.apiChanges
            .where((c) => c.affectedDeclaration?.name == fieldName);

        expect(changesFor('unchanged'), isEmpty);

        final modified = changesFor('modified').toList();
        expect(modified, hasLength(1));
        expect(modified.single.changeCode, ApiChangeCode.cf09);
        expect(modified.single.isBreaking, isFalse);
        expect(modified.single.type, ApiChangeType.changeCompatibleMinor);
        expect(
          modified.single.changeDescription,
          'Constant value of field "modified" changed. 1 -> 2',
        );

        final deconsted = changesFor('deconsted').toList();
        expect(deconsted, hasLength(1));
        expect(deconsted.single.changeCode, ApiChangeCode.cf10);
        expect(deconsted.single.isBreaking, isTrue);
        expect(
          deconsted.single.changeDescription,
          'Const modifier of field "deconsted" removed',
        );

        final promoted = changesFor('promotedToConst').toList();
        expect(promoted, hasLength(1));
        expect(promoted.single.changeCode, ApiChangeCode.cf10);
        expect(promoted.single.isBreaking, isFalse);
        expect(
          promoted.single.changeDescription,
          'Field "promotedToConst" became const',
        );
      },
    );

    test(
      'detects const removal of values that are not representable',
      () async {
        final oldApi = await analyzeSource('private_const', '''
class _Impl {
  const _Impl();
}

const Object topLevel = _Impl();

class Holder {
  static const Object staticField = _Impl();
}
''', dirName: 'v1');

        final newApi = await analyzeSource('private_const', '''
class _Impl {
  const _Impl();
}

final Object topLevel = _Impl();

class Holder {
  static final Object staticField = _Impl();
}
''', dirName: 'v2');

        final changes = PackageApiDiffer()
            .diff(oldApi: oldApi, newApi: newApi)
            .apiChanges;
        expect(
          changes.map((c) => (c.changeCode, c.isBreaking, c.changeDescription)),
          unorderedEquals([
            (
              ApiChangeCode.cf10,
              true,
              'Const modifier of field "topLevel" removed',
            ),
            (
              ApiChangeCode.cf10,
              true,
              'Const modifier of field "staticField" removed',
            ),
          ]),
        );
      },
    );

    test('describes values that are not representable', () async {
      final oldApi = await analyzeSource('representable', '''
class _Impl {
  const _Impl();
}

const Object value = 1;
void run({Object option = 1}) {}
''', dirName: 'v1');

      final newApi = await analyzeSource('representable', '''
class _Impl {
  const _Impl();
}

const Object value = _Impl();
void run({Object option = const _Impl()}) {}
''', dirName: 'v2');

      final changes = PackageApiDiffer()
          .diff(oldApi: oldApi, newApi: newApi)
          .apiChanges;
      expect(
        changes.map((c) => c.changeDescription),
        unorderedEquals([
          'Constant value of field "value" changed. 1 -> <not representable>',
          'Default value of parameter "option" changed. 1 -> <none or not representable>',
        ]),
      );
      expect(changes.every((c) => !c.isBreaking), isTrue);
    });

    test(
      'does not detect changes between values that are not representable',
      () async {
        final oldApi = await analyzeSource('private_swap', '''
class _ImplA {
  const _ImplA();
}

class _ImplB {
  const _ImplB();
}

const Object value = _ImplA();
void run({Object option = const _ImplA()}) {}
''', dirName: 'v1');

        final newApi = await analyzeSource('private_swap', '''
class _ImplA {
  const _ImplA();
}

class _ImplB {
  const _ImplB();
}

const Object value = _ImplB();
void run({Object option = const _ImplB()}) {}
''', dirName: 'v2');

        // documented limitation: api_summary cannot represent these values
        expect(
          PackageApiDiffer().diff(oldApi: oldApi, newApi: newApi).apiChanges,
          isEmpty,
        );
      },
    );

    test('detects static const field and structured default changes', () async {
      final oldApi = await analyzeSource('structured', '''
enum Mode { fast, slow }

class Base {
  const Base({this.retries = 3});
  final int retries;
}

class Child extends Base {
  const Child({super.retries});
}

class Api {
  static const int limit = 10;
  void list({List<int> values = const [1]}) {}
  void record({(int, {String s}) value = (1, s: 'a')}) {}
  void mode({Mode mode = Mode.fast}) {}
}
''', dirName: 'v1');

      final newApi = await analyzeSource('structured', '''
enum Mode { fast, slow }

class Base {
  const Base({this.retries = 5});
  final int retries;
}

class Child extends Base {
  const Child({super.retries});
}

class Api {
  static const int limit = 20;
  void list({List<int> values = const [2]}) {}
  void record({(int, {String s}) value = (2, s: 'a')}) {}
  void mode({Mode mode = Mode.slow}) {}
}
''', dirName: 'v2');

      final changes = PackageApiDiffer()
          .diff(oldApi: oldApi, newApi: newApi)
          .apiChanges;
      String describe(ApiChange change) =>
          '${change.contextTrace.reversed.map((d) => d.name).join('.')}: '
          '${change.changeDescription}';
      expect(
        changes.map(describe),
        unorderedEquals([
          'Base.new: Default value of parameter "retries" changed. 3 -> 5',
          // the default is inherited through the super parameter
          'Child.new: Default value of parameter "retries" changed. 3 -> 5',
          'Api.limit: Constant value of field "limit" changed. 10 -> 20',
          'Api.list: Default value of parameter "values" changed. [1] -> [2]',
          "Api.record: Default value of parameter \"value\" changed. (1, s: 'a') -> (2, s: 'a')",
          'Api.mode: Default value of parameter "mode" changed. Mode.fast -> Mode.slow',
        ]),
      );
      expect(changes.every((c) => !c.isBreaking), isTrue);
    });

    test('changes of experimental declarations are experimental', () async {
      final oldApi = await analyzeSource(
        'experimental',
        '''
import 'package:meta/meta.dart';

class Api {
  @experimental
  void run({int count = 1}) {}
  @experimental
  void typed(int value) {}
  @experimental
  static const int limit = 1;
}
''',
        dirName: 'v1',
        dependsOnMeta: true,
      );

      final newApi = await analyzeSource(
        'experimental',
        '''
import 'package:meta/meta.dart';

class Api {
  @experimental
  void run({int count = 2}) {}
  @experimental
  void typed(String value) {}
  @experimental
  static final int limit = 1;
}
''',
        dirName: 'v2',
        dependsOnMeta: true,
      );

      final changes = PackageApiDiffer()
          .diff(oldApi: oldApi, newApi: newApi)
          .apiChanges;
      expect(changes.map((c) => c.changeCode), contains(ApiChangeCode.ce08));
      expect(changes.map((c) => c.changeCode), contains(ApiChangeCode.ce17));
      expect(changes.map((c) => c.changeCode), contains(ApiChangeCode.cf10));
      expect(changes.every((c) => c.isExperimental), isTrue);
      expect(changes.every((c) => !c.isBreaking), isTrue);
    });
  });
}
