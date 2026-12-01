import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  test('adding a member to a type that is only passed to a callback is not '
      'breaking', () async {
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
    expect(change.changeDescription, 'Field "description" added');
    expect(change.isBreaking, isFalse);
  });
}
