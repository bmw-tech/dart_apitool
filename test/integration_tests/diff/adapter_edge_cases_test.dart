import 'dart:io';

import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  group('adapter and differ edge cases', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'dart_apitool_adapter_edge_cases_',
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
      'adding an optional parameter to a static method or constructor on a required interface is non-breaking',
      () async {
        final oldApi = await analyzeSource('req_static_ctor', '''
abstract class RequiredInterface {
  const RequiredInterface({int a = 0});
  static void helper({int a = 0}) {}
  void instanceMethod({int a = 0});
}

void accept(RequiredInterface value) {}
''', dirName: 'v1');

        final newApi = await analyzeSource('req_static_ctor', '''
abstract class RequiredInterface {
  const RequiredInterface({int a = 0, bool extra = false});
  static void helper({int a = 0, bool extra = false}) {}
  void instanceMethod({int a = 0, bool extra = false});
}

void accept(RequiredInterface value) {}
''', dirName: 'v2');

        final diff = PackageApiDiffer().diff(oldApi: oldApi, newApi: newApi);

        ApiChange changeFor(String execName) => diff.apiChanges.singleWhere(
          (c) => c.contextTrace.any((d) => d.name == execName),
        );

        final ctorChange = changeFor('new');
        expect(ctorChange.changeCode, ApiChangeCode.ce02);
        expect(ctorChange.isBreaking, isFalse);

        final staticChange = changeFor('helper');
        expect(staticChange.changeCode, ApiChangeCode.ce02);
        expect(staticChange.isBreaking, isFalse);

        final instanceChange = changeFor('instanceMethod');
        expect(instanceChange.changeCode, ApiChangeCode.ce02);
        expect(instanceChange.isBreaking, isTrue);
      },
    );

    test(
      'keeps unary and binary minus operators distinct when inheriting',
      () async {
        final api = await analyzeSource('operators_inherit', '''
abstract class BaseVec {
  BaseVec operator -();
  BaseVec operator -(BaseVec other);
}

class Vec extends BaseVec {
  @override
  Vec operator -(BaseVec other) => this;

  @override
  Vec operator -() => this;
}

abstract class SubVec extends BaseVec {
  @override
  SubVec operator -(BaseVec other);
}
''', dirName: 'ops');

        final subVec = api.interfaceDeclarations.singleWhere(
          (i) => i.name == 'SubVec',
        );
        final opNames = subVec.executableDeclarations
            .map((e) => e.name)
            .toSet();
        expect(opNames, containsAll(['unary-', 'binary-']));
      },
    );

    test(
      'does not resolve external types to a local typedef with the same name',
      () async {
        final packageDir = Directory(p.join(tempDir.path, 'typedef_collision'));
        final libDir = Directory(p.join(packageDir.path, 'lib'));
        final srcDir = Directory(p.join(libDir.path, 'src'));
        await srcDir.create(recursive: true);
        await File(p.join(packageDir.path, 'pubspec.yaml')).writeAsString('''
name: typedef_collision
version: 1.0.0
environment:
  sdk: ^3.12.0
''');
        await File(p.join(srcDir.path, 'hidden.dart')).writeAsString('''
class Hidden {}
''');
        await File(p.join(libDir.path, 'typedef_collision.dart')).writeAsString(
          '''
import 'dart:core' as core;
import 'src/hidden.dart';

typedef Duration = Hidden;

core.Duration getCoreDuration() => core.Duration.zero;
''',
        );

        final api = await PackageApiAnalyzer(
          packagePath: packageDir.path,
        ).analyzePrepared();
        final missingNames = api
            .rootDeclarationsWithoutEntryPointsAndVisibleOutsideTests
            .map((d) => d.name)
            .toSet();
        expect(missingNames, isNot(contains('Hidden')));
      },
    );

    test(
      'avoids capturing type parameters referenced in nested function type bounds',
      () async {
        final api = await analyzeSource('fn_bound_capture', '''
abstract class Base<E> {
  void accept<T>(E value, T other);
}

abstract class Sub<T> extends Base<void Function<U extends T>(U)> {}
''', dirName: 'fn_bound');

        final sub = api.interfaceDeclarations.singleWhere(
          (i) => i.name == 'Sub',
        );
        final accept = sub.executableDeclarations.singleWhere(
          (e) => e.name == 'accept',
        );
        expect(accept.typeParameterNames, ['T1']);
        expect(accept.parameters[0].typeName, 'void Function<U extends T>(U)');
        expect(accept.parameters[1].typeName, 'T1');
      },
    );

    test(
      'does not leak types referenced only by static members of a hidden base class',
      () async {
        final packageDir = Directory(p.join(tempDir.path, 'static_base_leak'));
        final libDir = Directory(p.join(packageDir.path, 'lib'));
        final srcDir = Directory(p.join(libDir.path, 'src'));
        await srcDir.create(recursive: true);
        await File(p.join(packageDir.path, 'pubspec.yaml')).writeAsString('''
name: static_base_leak
version: 1.0.0
environment:
  sdk: ^3.12.0
''');
        await File(p.join(srcDir.path, 'base.dart')).writeAsString('''
class Hidden {}

class Base {
  static Hidden create() => Hidden();
}

class Public extends Base {}
''');
        await File(p.join(libDir.path, 'static_base_leak.dart')).writeAsString(
          '''
export 'src/base.dart' show Public;
''',
        );

        final api = await PackageApiAnalyzer(
          packagePath: packageDir.path,
        ).analyzePrepared();
        final missingNames = api
            .rootDeclarationsWithoutEntryPointsAndVisibleOutsideTests
            .map((d) => d.name)
            .toSet();
        expect(missingNames, isNot(contains('Hidden')));
      },
    );
  });
}
