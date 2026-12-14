import 'package:dart_apitool/api_tool.dart';
import 'package:test/test.dart';
import 'package:path/path.dart' as path;

import '../helper/integration_test_helper.dart';

void main() {
  group('test_package_widening_types', () {
    late PackageApiAnalyzer packageAWithNarrowTypes;
    late PackageApiAnalyzer packageAWithWiderTypes;

    setUpAll(() {
      packageAWithNarrowTypes = PackageApiAnalyzer(
        packagePath: path.join(
          'test',
          'test_packages',
          'widening_types_diff',
          'package_a_with_narrow_types',
        ),
      );
      packageAWithWiderTypes = PackageApiAnalyzer(
        packagePath: path.join(
          'test',
          'test_packages',
          'widening_types_diff',
          'package_a_with_wider_types',
        ),
      );
    });
    group('widening types', () {
      late PackageApiDiffResult diffResult;
      setUpAll(() async {
        // `ClassA` can be implemented, so widening the parameter types of its
        // methods breaks overrides. This group checks the rules for callers.
        diffResult =
            PackageApiDiffer(
              options: const PackageApiDifferOptions(
                doIgnoreRequiredness: true,
              ),
            ).diff(
              oldApi: await packageAWithNarrowTypes.analyzePrepared(),
              newApi: await packageAWithWiderTypes.analyzePrepared(),
            );
      });

      test('is breaking for methods that can be overridden', () async {
        final defaultDiffResult = PackageApiDiffer().diff(
          oldApi: await packageAWithNarrowTypes.analyzePrepared(),
          newApi: await packageAWithWiderTypes.analyzePrepared(),
        );
        final paramChanges = defaultDiffResult.apiChanges.where(
          (ac) =>
              ac.changeDescription.contains('stringParam') ||
              ac.changeDescription.contains('localTypeParam'),
        );
        expect(paramChanges, hasLength(2));
        expect(paramChanges.every((ac) => ac.isBreaking), isTrue);
      });

      test(
        'detects type change in stringParam of someMethod which is not breaking',
        () {
          final stringParamChange = diffResult.apiChanges
              .where((ac) => ac.changeDescription.contains('stringParam'))
              .single;
          expect(stringParamChange.isBreaking, isFalse);
        },
      );

      test(
        'detects type change in localTypeParam of methodUsingLocalType which is not breaking',
        () {
          final localTypeParamChange = diffResult.apiChanges
              .where((ac) => ac.changeDescription.contains('localTypeParam'))
              .single;
          expect(localTypeParamChange.isBreaking, isFalse);
        },
      );
    });
    group('narrowing types', () {
      late PackageApiDiffResult diffResult;
      setUpAll(() async {
        diffResult = PackageApiDiffer().diff(
          oldApi: await packageAWithWiderTypes.analyzePrepared(),
          newApi: await packageAWithNarrowTypes.analyzePrepared(),
        );
      });

      test(
        'detects type change in stringParam of someMethod which is breaking',
        () {
          final stringParamChange = diffResult.apiChanges
              .where((ac) => ac.changeDescription.contains('stringParam'))
              .single;
          expect(stringParamChange.isBreaking, isTrue);
        },
      );

      test(
        'detects type change in localTypeParam of methodUsingLocalType which is breaking',
        () {
          final localTypeParamChange = diffResult.apiChanges
              .where((ac) => ac.changeDescription.contains('localTypeParam'))
              .single;
          expect(localTypeParamChange.isBreaking, isTrue);
        },
      );
    });
  });
}
