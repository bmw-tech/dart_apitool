import 'package:parity_util/parity_util.dart';
import 'package:test/test.dart';

void main() {
  group('ParityTargetManifest', () {
    final manifest = ParityTargetManifest.fromJson({
      'suites': {
        'popular': [
          {
            'name': 'http',
            'oldRef': 'pub://http/1.2.2',
            'newRef': 'pub://http/1.3.0',
          },
          {
            'name': 'riverpod',
            'oldRef': 'pub://riverpod/2.5.1',
            'newRef': 'pub://riverpod/2.6.1',
          },
        ],
        'ecosystem': [
          {
            'name': 'firehose_local',
            'oldRef': 'pub://firehose/0.13.0',
            'newRef': 'ecosystem://pkgs/firehose',
          },
        ],
      },
    });

    test('selects named suite and all suites', () {
      expect(manifest.select(suite: 'popular').map((t) => t.name), [
        'http',
        'riverpod',
      ]);
      expect(manifest.select(suite: 'all').map((t) => t.name), [
        'http',
        'riverpod',
        'firehose_local',
      ]);
    });

    test('filters by target names', () {
      final selected = manifest.select(
        suite: 'all',
        targetFilter: {'riverpod'},
      );
      expect(selected.map((t) => t.name), ['riverpod']);
    });

    test('resolves ecosystem:// refs', () {
      final target = manifest.select(suite: 'ecosystem').single;
      expect(target.requiresEcosystemRepo, isTrue);
      expect(
        target.resolveRef(target.newRef, ecosystemRepoPath: '/tmp/eco'),
        '/tmp/eco/pkgs/firehose',
      );
      expect(
        target.resolveRef(target.oldRef, ecosystemRepoPath: '/tmp/eco'),
        'pub://firehose/0.13.0',
      );
    });
  });

  group('ParityComparator.compareDiffJson', () {
    Map<String, Object?> makeReport({
      required List<Map<String, Object?>> breakingChildren,
      bool versionSuccess = true,
      String neededVersion = '1.0.0',
    }) {
      return {
        'report': {
          'breakingChanges': {
            'label': 'BREAKING CHANGES',
            'children': breakingChildren,
          },
          'nonBreakingChanges': {
            'label': 'Non-Breaking changes',
            'children': <Object?>[],
          },
        },
        'versionCheck': {
          'isSuccess': versionSuccess,
          'neededVersion': neededVersion,
        },
      };
    }

    test('returns empty list for identical reports', () {
      final report = makeReport(
        breakingChildren: [
          {
            'label': 'Class Foo',
            'children': [
              {
                'label': 'Method bar',
                'changeCode': 'CE08',
                'type': 'major',
                'changeDescription': 'Parameter type changed',
              },
            ],
          },
        ],
      );
      expect(ParityComparator.compareDiffJson(report, report), isEmpty);
    });

    test('includes declaration context path in diff output', () {
      final baseline = makeReport(
        breakingChildren: [
          {
            'label': 'Class AutoDisposeProviderRef',
            'children': [
              {
                'label': 'Method watch',
                'changeCode': 'CE08',
                'type': 'major',
                'changeDescription': 'Type of parameter "provider" changed.',
              },
            ],
          },
        ],
      );
      final candidate = makeReport(breakingChildren: const []);

      final diffs = ParityComparator.compareDiffJson(baseline, candidate);
      expect(
        diffs,
        contains(
          '    - BASELINE ONLY: Class AutoDisposeProviderRef -> Method watch: '
          '[CE08/major] Type of parameter "provider" changed.',
        ),
      );
    });

    test('detects versionCheck differences', () {
      final baseline = makeReport(
        breakingChildren: const [],
        neededVersion: '1.1.0',
      );
      final candidate = makeReport(
        breakingChildren: const [],
        neededVersion: '2.0.0',
      );
      final diffs = ParityComparator.compareDiffJson(baseline, candidate);
      expect(diffs.any((line) => line.contains('diff.versionCheck')), isTrue);
    });
  });

  group('ParityComparator.compareExtractJson', () {
    test('detects interface and member differences', () {
      final baseline = {
        'packageApi': {
          'interfaceDeclarations': [
            {
              'name': 'Foo',
              'isRequired': false,
              'superTypeNames': ['Object'],
              'executableDeclarations': [
                {'name': 'a'},
              ],
              'fieldDeclarations': <Object?>[],
            },
          ],
          'executableDeclarations': <Object?>[],
          'fieldDeclarations': <Object?>[],
          'typeAliasDeclarations': <Object?>[],
        },
        'missingEntryPoints': <Object?>[],
      };
      final candidate = {
        'packageApi': {
          'interfaceDeclarations': [
            {
              'name': 'Foo',
              'isRequired': true,
              'superTypeNames': ['Object'],
              'executableDeclarations': [
                {'name': 'a'},
                {'name': 'b'},
              ],
              'fieldDeclarations': <Object?>[],
            },
          ],
          'executableDeclarations': <Object?>[],
          'fieldDeclarations': <Object?>[],
          'typeAliasDeclarations': <Object?>[],
        },
        'missingEntryPoints': <Object?>[],
      };

      final diffs = ParityComparator.compareExtractJson(baseline, candidate);
      expect(diffs.any((l) => l.contains('extract.required')), isTrue);
      expect(diffs.any((l) => l.contains('extract.members')), isTrue);
    });
  });
}
