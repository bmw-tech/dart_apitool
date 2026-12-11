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
        'internal_declarations',
        'package_a_$version',
      ),
    ).analyzePrepared();
    oldApi = await analyze('v1');
    newApi = await analyze('v2');
  });

  Iterable<String> interfaceNames(PackageApi api) =>
      api.interfaceDeclarations.map((i) => i.name);

  test('internal members are not part of the API', () {
    final public = oldApi.interfaceDeclarations.singleWhere(
      (i) => i.name == 'Public',
    );
    expect(
      public.executableDeclarations.map((e) => e.name),
      unorderedEquals(['new', 'visible']),
    );
    expect(public.fieldDeclarations, isEmpty);
  });

  test('unreferenced internal declarations are not part of the API', () {
    expect(interfaceNames(oldApi), isNot(contains('InternalOnly')));
    expect(
      oldApi.executableDeclarations.map((e) => e.name),
      isNot(contains('internalFunction')),
    );
    expect(
      oldApi.typeAliasDeclarations.map((t) => t.name),
      isNot(contains('InternalAlias')),
    );
  });

  test('types only reachable through internal members are dropped', () {
    expect(interfaceNames(oldApi), isNot(contains('_Helper')));
  });

  test('internal declarations referenced by the API are kept', () {
    final referenced = oldApi.interfaceDeclarations.singleWhere(
      (i) => i.name == 'InternalReferenced',
    );
    expect(
      referenced.executableDeclarations.map((e) => e.name),
      contains('member'),
    );
  });

  test('only changes to the referenced internal declaration are reported', () {
    final changes = PackageApiDiffer()
        .diff(oldApi: oldApi, newApi: newApi)
        .apiChanges;
    expect(changes, hasLength(1));
    final change = changes.single;
    expect(change.isBreaking, isTrue);
    expect(change.changeDescription, contains('"member" removed'));
    expect(
      change.contextTrace.whereType<InterfaceDeclaration>().single.name,
      'InternalReferenced',
    );
  });

  test('internal members are dropped without internal declarations', () async {
    final api = await PackageApiAnalyzer(
      packagePath: path.join(
        'test',
        'test_packages',
        'internal_declarations',
        'members_only',
      ),
    ).analyzePrepared();
    expect(
      api.interfaceDeclarations
          .singleWhere((i) => i.name == 'Public')
          .executableDeclarations
          .map((e) => e.name),
      unorderedEquals(['new', 'visible']),
    );
  });
}
