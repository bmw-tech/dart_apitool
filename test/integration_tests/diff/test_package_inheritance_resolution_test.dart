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

  test(
    'first-wins inheritance picks the first declared interface signature',
    () {
      final combined = declaration(oldApi, 'Combined');
      expect(
        combined.executableDeclarations
            .singleWhere((m) => m.name == 'read')
            .returnTypeName,
        'num',
      );
      expect(
        combined.fieldDeclarations
            .singleWhere((f) => f.name == 'value')
            .typeName,
        'num',
      );

      for (final (api, type) in [(oldApi, 'int'), (newApi, 'double')]) {
        final reversed = declaration(api, 'Reversed');
        expect(
          reversed.executableDeclarations
              .singleWhere((m) => m.name == 'read')
              .returnTypeName,
          type,
        );
        expect(
          reversed.fieldDeclarations
              .singleWhere((f) => f.name == 'value')
              .typeName,
          type,
        );
      }

      final changes = PackageApiDiffer()
          .diff(oldApi: oldApi, newApi: newApi)
          .apiChanges;
      expect(
        changes.any(
          (c) =>
              c.isBreaking &&
              c.contextTrace.whereType<InterfaceDeclaration>().any(
                (i) => i.name == 'Reversed',
              ) &&
              c.contextTrace.whereType<ExecutableDeclaration>().any(
                (m) => m.name == 'read',
              ),
        ),
        isTrue,
      );
    },
  );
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
