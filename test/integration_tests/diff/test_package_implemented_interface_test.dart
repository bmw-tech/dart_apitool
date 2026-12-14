import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  group('test_package_implemented_interface', () {
    late PackageApi apiV1;
    late PackageApi apiV2;

    setUpAll(() async {
      Future<PackageApi> analyze(String version) => PackageApiAnalyzer(
        packagePath: path.join(
          'test',
          'test_packages',
          'implemented_interface',
          'package_a_$version',
        ),
      ).analyzePrepared();
      apiV1 = await analyze('v1');
      apiV2 = await analyze('v2');
    });

    test('members of an implemented interface are part of the API', () {
      final shape = apiV1.interfaceDeclarations.singleWhere(
        (id) => id.name == 'Shape',
      );
      expect(
        shape.executableDeclarations.map((ed) => ed.name),
        unorderedEquals(['new', 'parse', 'rename']),
      );
      expect(
        shape.fieldDeclarations.map((fd) => fd.name),
        unorderedEquals(['label', 'name']),
      );
    });

    test('the getter determines the type of a field', () {
      final label = apiV1.interfaceDeclarations
          .singleWhere((id) => id.name == 'Shape')
          .fieldDeclarations
          .singleWhere((fd) => fd.name == 'label');
      expect(label.typeName, 'String');
      expect(label.isWriteable, isTrue);
    });

    test('static members are not inherited', () {
      final square = apiV1.interfaceDeclarations.singleWhere(
        (id) => id.name == 'Square',
      );
      expect(
        square.executableDeclarations.map((ed) => ed.name),
        unorderedEquals(['new', 'rename']),
      );
    });

    String describe(ApiChange change) =>
        '${change.contextTrace.whereType<InterfaceDeclaration>().last.name}: '
        '${change.changeDescription}${change.isBreaking ? ' (breaking)' : ''}';

    test('changes of base types are reported for the subtypes', () {
      final diffResult = PackageApiDiffer().diff(oldApi: apiV1, newApi: apiV2);
      expect(
        diffResult.apiChanges.map(describe),
        unorderedEquals([
          'Shape: Method "rename" removed (breaking)',
          'Square: Method "rename" removed (breaking)',
          // consumers implementing `Database` or `Executor` need to add the
          // method
          'Database: Method "query" added (required) (breaking)',
          'Executor: Method "query" added (required) (breaking)',
        ]),
      );
    });
  });
}
