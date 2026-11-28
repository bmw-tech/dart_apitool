import 'package:dart_apitool/api_tool.dart';
import 'package:test/test.dart';
import 'package:path/path.dart' as path;

import '../helper/integration_test_helper.dart';

void main() {
  group('test_package_experimental_library', () {
    late PackageApiAnalyzer packageAV1;
    late PackageApiAnalyzer packageAV2;

    setUpAll(() {
      packageAV1 = PackageApiAnalyzer(
        packagePath: path.join(
          'test',
          'test_packages',
          'experimental_library',
          'package_a_v1',
        ),
      );
      packageAV2 = PackageApiAnalyzer(
        packagePath: path.join(
          'test',
          'test_packages',
          'experimental_library',
          'package_a_v2',
        ),
      );
    });

    group('analysis', () {
      late PackageApi packageApi;
      setUpAll(() async {
        packageApi = await packageAV1.analyzePrepared();
      });

      bool isInterfaceExperimental(String name) => packageApi
          .interfaceDeclarations
          .singleWhere((declaration) => declaration.name == name)
          .isExperimental;

      test('marks interfaces only exported by experimental libraries', () {
        expect(isInterfaceExperimental('ExperimentalClass'), isTrue);
        expect(isInterfaceExperimental('RemovedExperimentalClass'), isTrue);
      });

      test('marks functions only exported by experimental libraries', () {
        expect(
          packageApi.executableDeclarations
              .singleWhere(
                (declaration) => declaration.name == 'keptExperimentalFunction',
              )
              .isExperimental,
          isTrue,
        );
      });

      test('keeps interfaces exported by a stable library stable', () {
        expect(isInterfaceExperimental('StableClass'), isFalse);
        expect(isInterfaceExperimental('SharedClass'), isFalse);
      });
    });

    group('diff', () {
      late PackageApiDiffResult diffResult;
      setUpAll(() async {
        diffResult = PackageApiDiffer().diff(
          oldApi: await packageAV1.analyzePrepared(),
          newApi: await packageAV2.analyzePrepared(),
        );
      });

      Iterable<ApiChange> changesFor(String name, {String? parentName}) =>
          diffResult.apiChanges.where(
            (change) =>
                change.affectedDeclaration?.name == name &&
                (parentName == null ||
                    change.contextTrace.any(
                      (declaration) => declaration.name == parentName,
                    )),
          );

      test('removing an experimental interface is not breaking', () {
        final changes = changesFor('RemovedExperimentalClass');
        expect(changes, hasLength(1));
        expect(changes.single.type, ApiChangeType.remove);
        expect(changes.single.isBreaking, isFalse);
      });

      test('removing an experimental function is not breaking', () {
        final changes = changesFor('removedExperimentalFunction');
        expect(changes, hasLength(1));
        expect(changes.single.type, ApiChangeType.remove);
        expect(changes.single.isBreaking, isFalse);
      });

      test(
        'removing a member of an experimental interface is not breaking',
        () {
          final changes = changesFor(
            'removeMe',
            parentName: 'ExperimentalClass',
          );
          expect(changes, hasLength(1));
          expect(changes.single.isBreaking, isFalse);
        },
      );

      test('removing a member of a stable interface is breaking', () {
        final changes = changesFor('removeMe', parentName: 'SharedClass');
        expect(changes, hasLength(1));
        expect(changes.single.isBreaking, isTrue);
      });

      test('moving an interface to an experimental library is breaking', () {
        final breakingChanges = changesFor(
          'StableClass',
        ).where((change) => change.isBreaking);
        expect(breakingChanges, hasLength(1));
        expect(breakingChanges.single.changeCode, ApiChangeCode.ci10);
      });
    });
  });
}
