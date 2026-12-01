import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  test('exporting a type that is used in the API is reported once', () async {
    PackageApiAnalyzer analyzer(String version) => PackageApiAnalyzer(
      packagePath: path.join(
        'test',
        'test_packages',
        'export_added',
        'package_a_$version',
      ),
    );

    final diffResult = PackageApiDiffer().diff(
      oldApi: await analyzer('v1').analyzePrepared(),
      newApi: await analyzer('v2').analyzePrepared(),
    );

    final change = diffResult.apiChanges.single;
    expect(change.changeCode, ApiChangeCode.cp01);
    expect(change.affectedDeclaration?.name, 'ClassB');
  });
}
