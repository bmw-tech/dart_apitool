import 'dart:convert';
import 'dart:io';

/// A single package comparison target defined in `targets.json`.
final class ParityTarget {
  /// Human-readable target identifier (e.g. `riverpod`, `firehose_td_package1`).
  final String name;

  /// Suite name this target belongs to (e.g. `popular`, `ecosystem`).
  final String suite;

  /// Old package reference (`pub://...`, `ecosystem://...`, or filesystem path).
  final String oldRef;

  /// New package reference (`pub://...`, `ecosystem://...`, or filesystem path).
  final String newRef;

  const ParityTarget({
    required this.name,
    required this.suite,
    required this.oldRef,
    required this.newRef,
  });

  /// Whether either reference points into the `dart-lang/ecosystem` checkout.
  bool get requiresEcosystemRepo =>
      oldRef.startsWith('ecosystem://') || newRef.startsWith('ecosystem://');

  /// Resolves `ecosystem://` references against [ecosystemRepoPath].
  String resolveRef(String ref, {String? ecosystemRepoPath}) {
    const prefix = 'ecosystem://';
    if (!ref.startsWith(prefix)) {
      return ref;
    }
    if (ecosystemRepoPath == null) {
      throw StateError(
        'Target "$name" requires a dart-lang/ecosystem checkout to resolve "$ref".',
      );
    }
    final relative = ref.substring(prefix.length);
    return '$ecosystemRepoPath/$relative';
  }
}

/// Loads target suites from a JSON manifest file.
final class ParityTargetManifest {
  final Map<String, List<ParityTarget>> suites;

  const ParityTargetManifest(this.suites);

  factory ParityTargetManifest.fromFile(File file) {
    final decoded = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    return ParityTargetManifest.fromJson(decoded);
  }

  factory ParityTargetManifest.fromJson(Map<String, Object?> json) {
    final rawSuites = json['suites'] as Map<String, Object?>? ?? const {};
    final parsed = <String, List<ParityTarget>>{};
    for (final entry in rawSuites.entries) {
      final suiteName = entry.key;
      final rawTargets = entry.value as List<Object?>? ?? const [];
      parsed[suiteName] = [
        for (final raw in rawTargets)
          _parseTarget(suiteName, raw as Map<String, Object?>),
      ];
    }
    return ParityTargetManifest(parsed);
  }

  static ParityTarget _parseTarget(String suite, Map<String, Object?> json) {
    return ParityTarget(
      name: json['name'] as String,
      suite: suite,
      oldRef: json['oldRef'] as String,
      newRef: json['newRef'] as String,
    );
  }

  /// Selects targets for [suite] (`all` or a named suite) and optional
  /// [targetFilter] names.
  List<ParityTarget> select({
    required String suite,
    Set<String>? targetFilter,
  }) {
    final selected = <ParityTarget>[];
    if (suite == 'all') {
      for (final targets in suites.values) {
        selected.addAll(targets);
      }
    } else {
      final targets = suites[suite];
      if (targets == null) {
        throw ArgumentError(
          'Unknown suite "$suite". Available suites: ${suites.keys.join(', ')}, all.',
        );
      }
      selected.addAll(targets);
    }
    if (targetFilter == null || targetFilter.isEmpty) {
      return selected;
    }
    return selected.where((t) => targetFilter.contains(t.name)).toList();
  }
}
