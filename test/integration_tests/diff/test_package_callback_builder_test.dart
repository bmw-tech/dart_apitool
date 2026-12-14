import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  // The Dart SemVer guide treats adding a member to a class that can be
  // implemented as breaking, no matter how the class is used
  // (https://dart.dev/tools/pub/semver-rules#unrestricted-classes-class-and-abstract-class).
  test('adding a member to a type that is only passed to a callback is '
      'breaking if the type can be implemented', () async {
    PackageApiAnalyzer analyzer(String version) => PackageApiAnalyzer(
      packagePath: path.join(
        'test',
        'test_packages',
        'callback_builder',
        'package_a_$version',
      ),
    );

    final diffResult = PackageApiDiffer().diff(
      oldApi: await analyzer('v1').analyzePrepared(),
      newApi: await analyzer('v2').analyzePrepared(),
    );

    final change = diffResult.apiChanges.single;
    expect(change.changeDescription, 'Field "description" added (required)');
    expect(change.isBreaking, isTrue);
  });
}
