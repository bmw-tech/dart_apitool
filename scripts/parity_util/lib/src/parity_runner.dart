import 'dart:io';

import 'package:path/path.dart' as p;

import 'parity_comparator.dart';
import 'parity_targets.dart';

/// Result of comparing a single [ParityTarget].
final class TargetComparisonResult {
  final ParityTarget target;
  final List<String> diffLines;
  final List<String> extractLines;
  final String? error;

  const TargetComparisonResult({
    required this.target,
    this.diffLines = const [],
    this.extractLines = const [],
    this.error,
  });

  bool get isExactMatch =>
      error == null && diffLines.isEmpty && extractLines.isEmpty;
}

/// Runs `dart_apitool` for a baseline and candidate across [ParityTarget]s and
/// compares their JSON outputs.
final class ParityRunner {
  final String repoRoot;
  final String cacheDir;
  final String baselineSpec;
  final String candidatePath;
  final bool compareExtracts;
  final bool refreshBaseline;
  final IOSink output;

  ParityRunner({
    required this.repoRoot,
    required this.cacheDir,
    required this.baselineSpec,
    required this.candidatePath,
    required this.compareExtracts,
    required this.refreshBaseline,
    IOSink? output,
  }) : output = output ?? stdout;

  Future<List<TargetComparisonResult>> run(List<ParityTarget> targets) async {
    Directory(cacheDir).createSync(recursive: true);

    final baseline = await _prepareCheckout(baselineSpec);
    final candidate = _ResolvedCheckout(
      label: 'candidate',
      cacheKey: 'candidate',
      directory: p.normalize(p.absolute(candidatePath)),
    );

    String? ecosystemRepoPath;
    if (targets.any((t) => t.requiresEcosystemRepo)) {
      ecosystemRepoPath = await _ensureEcosystemRepo();
    }

    final baselineOutDir = Directory(
      p.join(cacheDir, 'baseline_outputs', baseline.cacheKey),
    )..createSync(recursive: true);
    final candidateOutDir = Directory(p.join(cacheDir, 'candidate_outputs'))
      ..createSync(recursive: true);

    output.writeln(
      'Comparing candidate (${candidate.directory}) against baseline '
      '(${baseline.label} -> ${baseline.directory})',
    );
    output.writeln('Targets: ${targets.length}');
    output.writeln('');

    final results = <TargetComparisonResult>[];
    for (final target in targets) {
      final oldRef = target.resolveRef(
        target.oldRef,
        ecosystemRepoPath: ecosystemRepoPath,
      );
      final newRef = target.resolveRef(
        target.newRef,
        ecosystemRepoPath: ecosystemRepoPath,
      );

      final result = await _runTarget(
        target: target,
        oldRef: oldRef,
        newRef: newRef,
        baseline: baseline,
        candidate: candidate,
        baselineOutDir: baselineOutDir,
        candidateOutDir: candidateOutDir,
      );
      results.add(result);
      _printTargetResult(result);
    }

    return results;
  }

  Future<TargetComparisonResult> _runTarget({
    required ParityTarget target,
    required String oldRef,
    required String newRef,
    required _ResolvedCheckout baseline,
    required _ResolvedCheckout candidate,
    required Directory baselineOutDir,
    required Directory candidateOutDir,
  }) async {
    final safeName = _sanitize(target.name);
    final baseDiffFile = File(
      p.join(baselineOutDir.path, '${safeName}_diff.json'),
    );
    final candDiffFile = File(
      p.join(candidateOutDir.path, '${safeName}_diff.json'),
    );

    if (refreshBaseline || !baseDiffFile.existsSync()) {
      final r = await _runApiTool(
        checkoutDir: baseline.directory,
        args: [
          'diff',
          '--old',
          oldRef,
          '--new',
          newRef,
          '--report-format',
          'json',
          '--report-file-path',
          baseDiffFile.path,
          '--no-set-exit-on-version-check-failure',
        ],
      );
      if (r.exitCode != 0) {
        return TargetComparisonResult(
          target: target,
          error:
              'Baseline diff failed (exit ${r.exitCode}): ${_tail(r.stderr)}',
        );
      }
    }

    if (candDiffFile.existsSync()) {
      candDiffFile.deleteSync();
    }
    final candDiffResult = await _runApiTool(
      checkoutDir: candidate.directory,
      args: [
        'diff',
        '--old',
        oldRef,
        '--new',
        newRef,
        '--report-format',
        'json',
        '--report-file-path',
        candDiffFile.path,
        '--no-set-exit-on-version-check-failure',
      ],
    );
    if (candDiffResult.exitCode != 0) {
      return TargetComparisonResult(
        target: target,
        error:
            'Candidate diff failed (exit ${candDiffResult.exitCode}): '
            '${_tail(candDiffResult.stderr)}',
      );
    }

    final diffLines = ParityComparator.compareDiffFiles(
      baseDiffFile,
      candDiffFile,
    );

    var extractLines = const <String>[];
    if (compareExtracts) {
      final baseExtFile = File(
        p.join(baselineOutDir.path, '${safeName}_extract.json'),
      );
      final candExtFile = File(
        p.join(candidateOutDir.path, '${safeName}_extract.json'),
      );

      if (refreshBaseline || !baseExtFile.existsSync()) {
        final r = await _runApiTool(
          checkoutDir: baseline.directory,
          args: ['extract', '--input', newRef, '--output', baseExtFile.path],
        );
        if (r.exitCode != 0) {
          return TargetComparisonResult(
            target: target,
            diffLines: diffLines,
            error:
                'Baseline extract failed (exit ${r.exitCode}): ${_tail(r.stderr)}',
          );
        }
      }

      if (candExtFile.existsSync()) {
        candExtFile.deleteSync();
      }
      final candExtResult = await _runApiTool(
        checkoutDir: candidate.directory,
        args: ['extract', '--input', newRef, '--output', candExtFile.path],
      );
      if (candExtResult.exitCode != 0) {
        return TargetComparisonResult(
          target: target,
          diffLines: diffLines,
          error:
              'Candidate extract failed (exit ${candExtResult.exitCode}): '
              '${_tail(candExtResult.stderr)}',
        );
      }

      extractLines = ParityComparator.compareExtractFiles(
        baseExtFile,
        candExtFile,
      );
    }

    return TargetComparisonResult(
      target: target,
      diffLines: diffLines,
      extractLines: extractLines,
    );
  }

  void _printTargetResult(TargetComparisonResult result) {
    final header = '${result.target.name} (${result.target.suite})';
    if (result.error != null) {
      output.writeln('$header: ERROR');
      output.writeln('  ${result.error}');
      return;
    }
    if (result.isExactMatch) {
      output.writeln('$header: EXACT MATCH');
      return;
    }
    output.writeln('$header: DIFF');
    for (final line in result.diffLines) {
      output.writeln(line);
    }
    for (final line in result.extractLines) {
      output.writeln(line);
    }
  }

  Future<_ResolvedCheckout> _prepareCheckout(String spec) async {
    final asDir = Directory(spec);
    if (asDir.existsSync() &&
        File(p.join(spec, 'bin', 'main.dart')).existsSync()) {
      final absPath = p.normalize(asDir.absolute.path);
      return _ResolvedCheckout(
        label: spec,
        cacheKey: 'dir_${_sanitize(absPath)}',
        directory: absPath,
      );
    }

    // Resolve git ref to a commit SHA so cached worktrees & outputs are exact.
    final revParse = await Process.run('git', [
      'rev-parse',
      '--verify',
      '$spec^{commit}',
    ], workingDirectory: repoRoot);
    if (revParse.exitCode != 0) {
      throw StateError(
        'Baseline "$spec" is neither an existing dart_apitool directory nor a '
        'valid git ref: ${revParse.stderr}',
      );
    }
    final sha = (revParse.stdout as String).trim();
    final shortSha = sha.substring(0, 12);
    final worktreeDir = Directory(p.join(cacheDir, 'worktrees', shortSha));

    if (!File(p.join(worktreeDir.path, 'bin', 'main.dart')).existsSync()) {
      worktreeDir.parent.createSync(recursive: true);
      output.writeln('Preparing baseline worktree for $spec ($shortSha)...');
      final add = await Process.run('git', [
        'worktree',
        'add',
        '--detach',
        worktreeDir.path,
        sha,
      ], workingDirectory: repoRoot);
      if (add.exitCode != 0) {
        throw StateError('Failed to create git worktree: ${add.stderr}');
      }
      final pubGet = await Process.run(Platform.resolvedExecutable, [
        'pub',
        'get',
      ], workingDirectory: worktreeDir.path);
      if (pubGet.exitCode != 0) {
        throw StateError(
          'dart pub get failed in baseline worktree: ${pubGet.stderr}',
        );
      }
    }

    return _ResolvedCheckout(
      label: '$spec ($shortSha)',
      cacheKey: shortSha,
      directory: worktreeDir.path,
    );
  }

  Future<String> _ensureEcosystemRepo() async {
    final ecoDir = Directory(p.join(cacheDir, 'ecosystem'));
    if (Directory(p.join(ecoDir.path, '.git')).existsSync()) {
      return ecoDir.path;
    }
    output.writeln('Cloning dart-lang/ecosystem into ${ecoDir.path}...');
    final clone = await Process.run('git', [
      'clone',
      '--depth',
      '1',
      'https://github.com/dart-lang/ecosystem.git',
      ecoDir.path,
    ]);
    if (clone.exitCode != 0) {
      throw StateError('Failed to clone dart-lang/ecosystem: ${clone.stderr}');
    }
    return ecoDir.path;
  }

  Future<ProcessResult> _runApiTool({
    required String checkoutDir,
    required List<String> args,
  }) {
    final binPath = p.join(checkoutDir, 'bin', 'main.dart');
    return Process.run(Platform.resolvedExecutable, [
      binPath,
      ...args,
    ], workingDirectory: checkoutDir);
  }

  static String _sanitize(String value) =>
      value.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  static String _tail(Object? raw, {int maxChars = 400}) {
    final text = '$raw'.trim();
    if (text.length <= maxChars) return text;
    return text.substring(text.length - maxChars);
  }
}

final class _ResolvedCheckout {
  final String label;
  final String cacheKey;
  final String directory;

  const _ResolvedCheckout({
    required this.label,
    required this.cacheKey,
    required this.directory,
  });
}
