import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  late PackageApi oldApi;
  late PackageApi newApi;
  setUpAll(() async {
    Future<PackageApi> analyze(String version) => PackageApiAnalyzer(
      packagePath: path.join(
        'test',
        'test_packages',
        'inheritance_resolution',
        'package_a_$version',
      ),
    ).analyzePrepared();
    oldApi = await analyze('v1');
    newApi = await analyze('v2');
  });

  InterfaceDeclaration declaration(PackageApi api, String name) =>
      api.interfaceDeclarations.singleWhere((i) => i.name == name);

  test('substituted inherited parameters retain input usages', () {
    expect(declaration(oldApi, 'Value').isRequired, isTrue);
    final changes = PackageApiDiffer()
        .diff(oldApi: oldApi, newApi: newApi)
        .apiChanges;
    final added = changes.singleWhere(
      (c) => c.changeDescription.contains('"added"'),
    );
    expect(added.isBreaking, isTrue);
  });

  for (final name in ['Combined', 'Reversed']) {
    test('$name selects the most specific substituted return and getter', () {
      for (final (api, type) in [(oldApi, 'int'), (newApi, 'double')]) {
        final combined = declaration(api, name);
        expect(
          combined.executableDeclarations
              .singleWhere((m) => m.name == 'read')
              .returnTypeName,
          type,
        );
        expect(
          combined.fieldDeclarations
              .singleWhere((f) => f.name == 'value')
              .typeName,
          type,
        );
      }
    });
    test('$name accepts the wider inherited parameter', () {
      expect(
        declaration(oldApi, name).executableDeclarations
            .singleWhere((m) => m.name == 'write')
            .parameters
            .single
            .typeName,
        'num',
      );
    });
    test('$name compares generic and higher order signatures', () {
      final members = declaration(oldApi, name).executableDeclarations;
      final generic = members.singleWhere((m) => m.name == 'generic');
      expect(generic.returnTypeName, 'int');
      expect(generic.typeParameterNames, ['F']);
      expect(generic.parameters.single.typeName, 'F');
      final option = members.singleWhere((m) => m.name == 'option');
      expect(option.returnTypeName, 'int');
      expect(
        option.parameters.map((p) => p.name),
        unorderedEquals(['value', 'extra']),
      );
      expect(option.parameters.every((p) => !p.isRequired), isTrue);
      expect(
        members.singleWhere((m) => m.name == 'record').returnTypeName,
        '(int, {int value})',
      );
      expect(
        members.singleWhere((m) => m.name == 'callback').returnTypeName,
        'int Function(num)',
      );
    });
    test('$name reports the inherited return change as breaking', () {
      final changes = PackageApiDiffer()
          .diff(oldApi: oldApi, newApi: newApi)
          .apiChanges;
      expect(
        changes.any(
          (c) =>
              c.isBreaking &&
              c.contextTrace.whereType<InterfaceDeclaration>().any(
                (i) => i.name == name,
              ) &&
              c.contextTrace.whereType<ExecutableDeclaration>().any(
                (m) => m.name == 'read',
              ),
        ),
        isTrue,
      );
    });
  }
  ExecutableDeclaration member(String interface, String name) => declaration(
    oldApi,
    interface,
  ).executableDeclarations.singleWhere((m) => m.name == name);

  for (final name in ['FutureOrFirst', 'FutureFirst']) {
    test('$name prefers Future over FutureOr returns', () {
      expect(member(name, 'load').returnTypeName, 'Future<int>');
      expect(member(name, 'loadNullable').returnTypeName, 'Future<int?>');
    });
  }
  for (final name in ['NumPickFirst', 'BoundPickFirst']) {
    test('$name compares type parameters through their bounds', () {
      expect(member(name, 'pick').returnTypeName, 'E');
      expect(member(name, 'sortKey').returnTypeName, 'E');
    });
  }
  test('class type parameters are compared through their bounds', () {
    expect(member('ClassBound', 'readBound').returnTypeName, 'T');
  });
  for (final name in ['UnboundedFirst', 'UnboundedSecond']) {
    test('$name treats unbounded type parameters as bound by Object?', () {
      expect(member(name, 'readAny').returnTypeName, 'E');
    });
  }
  test('explicit overrides are retained', () {
    expect(
      declaration(oldApi, 'OwnOverride').executableDeclarations
          .singleWhere((m) => m.name == 'read')
          .returnTypeName,
      'int',
    );
  });
  test('inherited accessors are joined into a readable and writable field', () {
    final field = declaration(
      oldApi,
      'SplitField',
    ).fieldDeclarations.singleWhere((f) => f.name == 'split');
    expect(field.isReadable, isTrue);
    expect(field.isWriteable, isTrue);
  });
}
