import 'package:dart_apitool/api_tool.dart';
import 'package:test/test.dart';
import 'package:path/path.dart' as path;

import '../helper/integration_test_helper.dart';

void main() {
  group('enum ctor and toString', () {
    late PackageApiAnalyzer packageAWithEnumCtorAndToString;
    late PackageApiAnalyzer packageAWithoutEnumCtorAndToString;

    setUpAll(() {
      packageAWithEnumCtorAndToString = PackageApiAnalyzer(
        packagePath: path.join(
          'test',
          'test_packages',
          'enum_and_tostring',
          'package_a_with_enum_ctor_and_tostring',
        ),
      );
      packageAWithoutEnumCtorAndToString = PackageApiAnalyzer(
        packagePath: path.join(
          'test',
          'test_packages',
          'enum_and_tostring',
          'package_a_without_enum_ctor_and_tostring',
        ),
      );
    });

    group('removing ctor and toString', () {
      late PackageApiDiffResult diffResult;
      setUp(() async {
        diffResult = PackageApiDiffer().diff(
          oldApi: await packageAWithEnumCtorAndToString.analyzePrepared(),
          newApi: await packageAWithoutEnumCtorAndToString.analyzePrepared(),
        );
      });
      test('making enum ctor private is no change at all', () {
        expect(
          diffResult.apiChanges
              .where((c) => c.changeDescription.contains('EnumA'))
              .isEmpty,
          isTrue,
        );
      });
      test('removing toString is no breaking change', () {
        expect(
          diffResult.apiChanges
              .where(
                (c) => c.changeDescription.contains('toString') && c.isBreaking,
              )
              .isEmpty,
          isTrue,
        );
      });
    });
    group('changing a class into an enum', () {
      late PackageApiDiffResult diffResult;
      setUp(() async {
        diffResult = PackageApiDiffer().diff(
          oldApi: await packageAWithEnumCtorAndToString.analyzePrepared(),
          newApi: await packageAWithoutEnumCtorAndToString.analyzePrepared(),
        );
      });
      test('adds the Enum super type without removing Object', () {
        final superTypeChanges = diffResult.apiChanges
            .where(
              (c) =>
                  c.affectedDeclaration?.name == 'Kind' &&
                  c.changeDescription.contains('Super Type'),
            )
            .toList();
        expect(
          superTypeChanges.map((c) => c.changeDescription),
          equals(['Super Type "Enum" added']),
        );
        expect(superTypeChanges.single.isBreaking, isFalse);
      });
      test('accepts Enum where the class was accepted', () {
        final parameterChange = diffResult.apiChanges.singleWhere(
          (c) =>
              c.changeDescription ==
              'Type of parameter "kind" changed. Kind -> Enum',
        );
        expect(parameterChange.isBreaking, isFalse);
      });
    });
    group('adding ctor and toString', () {
      late PackageApiDiffResult diffResult;
      setUp(() async {
        diffResult = PackageApiDiffer().diff(
          oldApi: await packageAWithoutEnumCtorAndToString.analyzePrepared(),
          newApi: await packageAWithEnumCtorAndToString.analyzePrepared(),
        );
      });
      test('making enum ctor public is no change at all', () {
        expect(
          diffResult.apiChanges
              .where((c) => c.changeDescription.contains('EnumA'))
              .isEmpty,
          isTrue,
        );
      });
      test('adding toString is no breaking change', () {
        expect(
          diffResult.apiChanges
              .where(
                (c) => c.changeDescription.contains('toString') && c.isBreaking,
              )
              .isEmpty,
          isTrue,
        );
      });
    });
  });
}
