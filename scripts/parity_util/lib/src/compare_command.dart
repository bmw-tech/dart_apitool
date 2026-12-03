import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import 'parity_runner.dart';
import 'parity_targets.dart';

/// CLI command to compare `dart_apitool` output between a baseline and
/// candidate across real-world packages.
final class CompareCommand extends Command<int> {
  @override
  final String name = 'compare';

  @override
  final String description =
      'Compare dart_apitool diff (and optionally extract) output between a '
      'baseline git ref/path and a candidate checkout.';

  CompareCommand() {
    argParser
      ..addOption(
        'baseline',
        abbr: 'b',
        defaultsTo: 'main',
        help:
            'Baseline git ref (e.g. main, upstream/main, v0.23.2) or path to a '
            'dart_apitool checkout.',
      )
      ..addOption(
        'candidate',
        abbr: 'c',
        help:
            'Path to the candidate dart_apitool checkout (defaults to the '
            'repository root).',
      )
      ..addOption(
        'suite',
        abbr: 's',
        defaultsTo: 'popular',
        help:
            'Target suite from targets.json to run (popular, ecosystem, extended, all).',
      )
      ..addMultiOption(
        'targets',
        abbr: 't',
        help: 'Optional subset of target names to run (e.g. -t http,riverpod).',
      )
      ..addFlag(
        'extract',
        negatable: false,
        help: 'Also run and compare `extract` JSON outputs.',
      )
      ..addOption(
        'cache-dir',
        help:
            'Directory for cached baseline worktrees, ecosystem repo, and '
            'baseline outputs (defaults to <repo>/.dart_tool/parity_cache).',
      )
      ..addFlag(
        'refresh-baseline',
        negatable: false,
        help: 'Re-run baseline even if cached baseline outputs already exist.',
      )
      ..addOption(
        'targets-file',
        help:
            'Path to a custom targets JSON manifest (defaults to '
            'scripts/parity_util/targets.json).',
      )
      ..addOption(
        'report-file',
        help: 'Optional path to write a copy of the comparison output.',
      )
      ..addFlag(
        'fail-on-diff',
        negatable: false,
        help: 'Exit with code 1 if any target has differences or errors.',
      );
  }

  @override
  Future<int> run() async {
    final results = argResults!;
    final repoRoot = _findRepoRoot();
    final candidatePath = results.option('candidate') ?? repoRoot;
    final baselineSpec = results.option('baseline')!;
    final suite = results.option('suite')!;
    final targetFilter = results.multiOption('targets').toSet();
    final compareExtracts = results.flag('extract');
    final refreshBaseline = results.flag('refresh-baseline');
    final failOnDiff = results.flag('fail-on-diff');
    final cacheDir =
        results.option('cache-dir') ??
        p.join(repoRoot, '.dart_tool', 'parity_cache');
    final targetsFile = File(
      results.option('targets-file') ??
          p.join(repoRoot, 'scripts', 'parity_util', 'targets.json'),
    );
    final reportFilePath = results.option('report-file');

    if (!targetsFile.existsSync()) {
      stderr.writeln('Targets manifest not found: ${targetsFile.path}');
      return 2;
    }

    final manifest = ParityTargetManifest.fromFile(targetsFile);
    final targets = manifest.select(
      suite: suite,
      targetFilter: targetFilter.isEmpty ? null : targetFilter,
    );
    if (targets.isEmpty) {
      stderr.writeln('No targets matched suite="$suite" filter=$targetFilter.');
      return 2;
    }

    final buffer = StringBuffer();
    final runner = ParityRunner(
      repoRoot: repoRoot,
      cacheDir: cacheDir,
      baselineSpec: baselineSpec,
      candidatePath: candidatePath,
      compareExtracts: compareExtracts,
      refreshBaseline: refreshBaseline,
    );

    final comparisonResults = await runner.run(targets);
    final exactCount = comparisonResults.where((r) => r.isExactMatch).length;
    final errorCount = comparisonResults.where((r) => r.error != null).length;
    final diffCount = comparisonResults.length - exactCount - errorCount;

    final summary =
        '\nSummary: $exactCount/${comparisonResults.length} exact match, '
        '$diffCount with diffs, $errorCount errors.';
    stdout.writeln(summary);

    if (reportFilePath != null) {
      for (final r in comparisonResults) {
        buffer.writeln(
          '${r.target.name} (${r.target.suite}): '
          '${r.error != null
              ? 'ERROR'
              : r.isExactMatch
              ? 'EXACT MATCH'
              : 'DIFF'}',
        );
        if (r.error != null) buffer.writeln('  ${r.error}');
        for (final l in r.diffLines) {
          buffer.writeln(l);
        }
        for (final l in r.extractLines) {
          buffer.writeln(l);
        }
      }
      buffer.writeln(summary);
      final reportFile = File(reportFilePath);
      reportFile.parent.createSync(recursive: true);
      reportFile.writeAsStringSync(buffer.toString());
      stdout.writeln('Report written to ${reportFile.path}');
    }

    if (errorCount > 0 || (failOnDiff && diffCount > 0)) {
      return 1;
    }
    return 0;
  }

  /// Walks upward from the current working directory to locate the
  /// `dart_apitool` repository root.
  static String _findRepoRoot() {
    var dir = Directory.current.absolute;
    while (true) {
      final mainBin = File(p.join(dir.path, 'bin', 'main.dart'));
      final parityTargets = File(
        p.join(dir.path, 'scripts', 'parity_util', 'targets.json'),
      );
      if (mainBin.existsSync() && parityTargets.existsSync()) {
        return dir.path;
      }
      final parent = dir.parent;
      if (parent.path == dir.path) {
        return Directory.current.absolute.path;
      }
      dir = parent;
    }
  }
}
