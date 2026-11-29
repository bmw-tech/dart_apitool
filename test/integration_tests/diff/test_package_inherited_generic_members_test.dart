import 'package:dart_apitool/api_tool.dart';
import 'package:test/test.dart';
import 'package:path/path.dart' as path;

import '../helper/integration_test_helper.dart';

void main() {
  group('test_package_inherited_generic_members', () {
    late PackageApi packageWithOverride;
    late PackageApi packageWithoutOverride;

    setUpAll(() async {
      packageWithOverride = await PackageApiAnalyzer(
        packagePath: path.join(
          'test',
          'test_packages',
          'inherited_generic_members',
          'package_a_with_override',
        ),
      ).analyzePrepared();
      packageWithoutOverride = await PackageApiAnalyzer(
        packagePath: path.join(
          'test',
          'test_packages',
          'inherited_generic_members',
          'package_a_without_override',
        ),
      ).analyzePrepared();
    });

    test('inherited members use the type arguments of the subclass', () {
      final intContainer = packageWithoutOverride.interfaceDeclarations
          .singleWhere((id) => id.name == 'IntContainer');
      final add = intContainer.executableDeclarations.singleWhere(
        (ed) => ed.name == 'add',
      );
      expect(add.parameters.single.typeName, 'int');
      final first = intContainer.fieldDeclarations.singleWhere(
        (fd) => fd.name == 'first',
      );
      expect(first.typeName, 'int?');
    });

    test('super types include those of the base types', () {
      final version = packageWithoutOverride.interfaceDeclarations.singleWhere(
        (id) => id.name == 'Version',
      );
      expect(
        version.superTypeNames,
        unorderedEquals([
          '_Base<int>',
          'Ordered<int>',
          'Comparable<int>',
          'Object',
        ]),
      );
    });

    test('a nullable member bound to dynamic stays dynamic', () {
      final maybe = packageWithoutOverride.interfaceDeclarations
          .singleWhere((id) => id.name == 'DynamicTransformer')
          .fieldDeclarations
          .singleWhere((fd) => fd.name == 'maybe');
      expect(maybe.typeName, 'dynamic');
    });

    test('a type parameter of the member named like a type argument is '
        'renamed', () {
      final convert = packageWithoutOverride.interfaceDeclarations
          .singleWhere((id) => id.name == 'Relay')
          .executableDeclarations
          .singleWhere((ed) => ed.name == 'convert');
      expect(convert.returnTypeName, 'T');
      expect(convert.typeParameterNames, ['T1']);
      expect(convert.parameters.map((p) => p.typeName), ['T', 'T1']);
    });

    test('removing an override that renamed a parameter is not breaking', () {
      final diffResult = PackageApiDiffer().diff(
        oldApi: packageWithOverride,
        newApi: packageWithoutOverride,
      );
      expect(
        diffResult.apiChanges.map((c) => c.changeDescription),
        equals(['Name of parameter "value" changed. value -> element']),
      );
      expect(diffResult.apiChanges.single.isBreaking, isFalse);
    });
  });
}
