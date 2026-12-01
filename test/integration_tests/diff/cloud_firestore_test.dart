import 'package:dart_apitool/api_tool.dart';
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  group('cloud_firestore version diff', () {
    group('4.3.1 to 4.3.2', () {
      final packageName = 'cloud_firestore';
      final retriever_4_3_1 = PackageApiRetriever(packageName, '4.3.1');
      final retriever_4_3_2 = PackageApiRetriever(packageName, '4.3.2');
      late PackageApi api_4_3_1;
      late PackageApiDiffResult diffResult;

      setUpAll(() async {
        api_4_3_1 = await retriever_4_3_1.retrieve();
        diffResult = PackageApiDiffer().diff(
          oldApi: api_4_3_1,
          newApi: await retriever_4_3_2.retrieve(),
        );
      });

      test('resolves the dependency versions the package allows', () {
        // Its SDK constraint ends at `<3.0.0`, which Dart 3 still accepts.
        // `FirebasePluginPlatform` only exists in the versions of
        // firebase_core_platform_interface that it allows.
        expect(
          api_4_3_1.interfaceDeclarations
              .singleWhere((id) => id.name == 'FirebaseFirestore')
              .superTypeNames,
          contains('FirebasePluginPlatform'),
        );
      });

      test(
        'compatible dependency changes lead to an expected patch change',
        () {
          expect(
            diffResult.apiChanges.every(
              (element) =>
                  !element.type.requiresMinorBump && !element.type.isBreaking,
            ),
            isTrue,
          );
        },
      );
    });
  });
}
