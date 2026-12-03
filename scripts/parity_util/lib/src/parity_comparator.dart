import 'dart:convert';
import 'dart:io';

/// Normalized entry for a single change in a `dart_apitool diff` JSON report.
final class FlattenedChange implements Comparable<FlattenedChange> {
  final String code;
  final String type;
  final String contextPath;
  final String description;

  const FlattenedChange({
    required this.code,
    required this.type,
    required this.contextPath,
    required this.description,
  });

  @override
  int compareTo(FlattenedChange other) {
    final c1 = contextPath.compareTo(other.contextPath);
    if (c1 != 0) return c1;
    final c2 = code.compareTo(other.code);
    if (c2 != 0) return c2;
    final c3 = type.compareTo(other.type);
    if (c3 != 0) return c3;
    return description.compareTo(other.description);
  }

  @override
  bool operator ==(Object other) =>
      other is FlattenedChange &&
      other.code == code &&
      other.type == type &&
      other.contextPath == contextPath &&
      other.description == description;

  @override
  int get hashCode => Object.hash(code, type, contextPath, description);

  @override
  String toString() => contextPath.isEmpty
      ? '[$code/$type] $description'
      : '$contextPath: [$code/$type] $description';
}

/// Compares `dart_apitool` JSON outputs (both `diff` and `extract`).
abstract final class ParityComparator {
  /// Flattens a JSON diff report section (`breakingChanges` or
  /// `nonBreakingChanges`) into sorted [FlattenedChange] entries with full
  /// context labels (e.g. `Class Foo -> Method bar`).
  static List<FlattenedChange> flattenChanges(Object? node) {
    if (node == null) return const [];
    final out = <FlattenedChange>[];

    void walk(Object? current, List<String> path) {
      if (current is Map<String, Object?>) {
        final label = _nodeLabel(current);
        final nextPath = label != null ? [...path, label] : path;
        final code = current['changeCode'];
        if (code is String && code.isNotEmpty) {
          out.add(
            FlattenedChange(
              code: code,
              type: '${current['type'] ?? ''}',
              contextPath: nextPath.join(' -> '),
              description: '${current['changeDescription'] ?? ''}',
            ),
          );
        }
        final children = current['children'];
        if (children is List<Object?>) {
          for (final child in children) {
            walk(child, nextPath);
          }
        }
      } else if (current is List<Object?>) {
        for (final item in current) {
          walk(item, path);
        }
      }
    }

    walk(node, const []);
    out.sort();
    return out;
  }

  static String? _nodeLabel(Map<String, Object?> node) {
    final raw = node['label'] ?? node['name'];
    if (raw is! String || raw.isEmpty) return null;
    // Skip root section banners like "BREAKING CHANGES" / "Non-Breaking changes"
    // so the context path starts at the declaration (e.g. "Class Foo").
    final normalized = raw.toLowerCase();
    if (normalized == 'breaking changes' ||
        normalized == 'non-breaking changes') {
      return null;
    }
    return raw;
  }

  /// Compares two `diff --report-format json` report files.
  /// Returns a list of human-readable difference lines (empty if exact match).
  static List<String> compareDiffFiles(
    File baselineFile,
    File candidateFile, {
    int maxItemsPerSection = 20,
  }) {
    final baseline =
        jsonDecode(baselineFile.readAsStringSync()) as Map<String, Object?>;
    final candidate =
        jsonDecode(candidateFile.readAsStringSync()) as Map<String, Object?>;
    return compareDiffJson(
      baseline,
      candidate,
      maxItemsPerSection: maxItemsPerSection,
    );
  }

  /// Compares two parsed `diff` JSON reports.
  static List<String> compareDiffJson(
    Map<String, Object?> baseline,
    Map<String, Object?> candidate, {
    int maxItemsPerSection = 20,
  }) {
    final diffs = <String>[];
    final baseReport = baseline['report'] as Map<String, Object?>? ?? const {};
    final candReport = candidate['report'] as Map<String, Object?>? ?? const {};

    for (final section in const ['breakingChanges', 'nonBreakingChanges']) {
      final baseChanges = flattenChanges(baseReport[section]);
      final candChanges = flattenChanges(candReport[section]);
      final baseCounts = _count(baseChanges);
      final candCounts = _count(candChanges);
      if (_mapsEqual(baseCounts, candCounts)) continue;

      diffs.add(
        '  diff.$section: baseline=${baseChanges.length} candidate=${candChanges.length}',
      );

      final onlyBaseline = _subtract(baseCounts, candCounts);
      final onlyCandidate = _subtract(candCounts, baseCounts);

      var shown = 0;
      for (final entry in onlyBaseline.entries) {
        if (shown >= maxItemsPerSection) {
          diffs.add(
            '    ... (${onlyBaseline.length - shown} more baseline-only entries)',
          );
          break;
        }
        final countPrefix = entry.value > 1 ? '${entry.value}x ' : '';
        diffs.add('    - BASELINE ONLY: $countPrefix${entry.key}');
        shown++;
      }

      shown = 0;
      for (final entry in onlyCandidate.entries) {
        if (shown >= maxItemsPerSection) {
          diffs.add(
            '    ... (${onlyCandidate.length - shown} more candidate-only entries)',
          );
          break;
        }
        final countPrefix = entry.value > 1 ? '${entry.value}x ' : '';
        diffs.add('    + CANDIDATE ONLY: $countPrefix${entry.key}');
        shown++;
      }
    }

    final baseVc = baseline['versionCheck'] as Map<String, Object?>?;
    final candVc = candidate['versionCheck'] as Map<String, Object?>?;
    if (baseVc?['isSuccess'] != candVc?['isSuccess'] ||
        baseVc?['neededVersion'] != candVc?['neededVersion']) {
      diffs.add('  diff.versionCheck: baseline=$baseVc vs candidate=$candVc');
    }

    return diffs;
  }

  /// Compares two `extract` JSON files.
  /// Returns a list of human-readable difference lines (empty if exact match).
  static List<String> compareExtractFiles(
    File baselineFile,
    File candidateFile,
  ) {
    final baseline =
        jsonDecode(baselineFile.readAsStringSync()) as Map<String, Object?>;
    final candidate =
        jsonDecode(candidateFile.readAsStringSync()) as Map<String, Object?>;
    return compareExtractJson(baseline, candidate);
  }

  /// Compares two parsed `extract` JSON outputs.
  static List<String> compareExtractJson(
    Map<String, Object?> baseline,
    Map<String, Object?> candidate,
  ) {
    final o = _summarizeExtract(baseline);
    final n = _summarizeExtract(candidate);
    final diffs = <String>[];

    for (final key in const [
      'interfaces',
      'required',
      'executables',
      'fields',
      'typeAliases',
    ]) {
      final oSet = o.sets[key]!;
      final nSet = n.sets[key]!;
      if (oSet.length != nSet.length || !oSet.containsAll(nSet)) {
        final onlyOld = (oSet.difference(nSet).toList()..sort());
        final onlyNew = (nSet.difference(oSet).toList()..sort());
        diffs.add(
          '  extract.$key: only_baseline=${onlyOld.take(10).toList()} (n=${onlyOld.length}), '
          'only_candidate=${onlyNew.take(10).toList()} (n=${onlyNew.length})',
        );
      }
    }

    final oMissing = o.missing.keys.toSet();
    final nMissing = n.missing.keys.toSet();
    if (oMissing.length != nMissing.length || !oMissing.containsAll(nMissing)) {
      final onlyOld = (oMissing.difference(nMissing).toList()..sort());
      final onlyNew = (nMissing.difference(oMissing).toList()..sort());
      diffs.add(
        '  extract.missingEntryPoints: only_baseline=$onlyOld, only_candidate=$onlyNew',
      );
    }

    final superDiffs = <String>[];
    final memberDiffs = <String>[];
    final commonIfaces =
        o.interfacesByName.keys
            .toSet()
            .intersection(n.interfacesByName.keys.toSet())
            .toList()
          ..sort();

    for (final name in commonIfaces) {
      final oi = o.interfacesByName[name]!;
      final ni = n.interfacesByName[name]!;

      final oSup = _stringSet(oi['superTypeNames']);
      final nSup = _stringSet(ni['superTypeNames']);
      if (oSup.length != nSup.length || !oSup.containsAll(nSup)) {
        superDiffs.add(
          '$name: -${oSup.difference(nSup).toList()..sort()} '
          '+${nSup.difference(oSup).toList()..sort()}',
        );
      }

      final oExec = _namedSet(oi['executableDeclarations']);
      final nExec = _namedSet(ni['executableDeclarations']);
      if (oExec.length != nExec.length || !oExec.containsAll(nExec)) {
        memberDiffs.add(
          '$name.exec: -${oExec.difference(nExec).toList()..sort()} '
          '+${nExec.difference(oExec).toList()..sort()}',
        );
      }

      final oField = _namedSet(oi['fieldDeclarations']);
      final nField = _namedSet(ni['fieldDeclarations']);
      if (oField.length != nField.length || !oField.containsAll(nField)) {
        memberDiffs.add(
          '$name.field: -${oField.difference(nField).toList()..sort()} '
          '+${nField.difference(oField).toList()..sort()}',
        );
      }
    }

    if (superDiffs.isNotEmpty) {
      diffs.add(
        '  extract.superTypes (${superDiffs.length}): ${superDiffs.take(5).join('; ')}',
      );
    }
    if (memberDiffs.isNotEmpty) {
      diffs.add(
        '  extract.members (${memberDiffs.length}): ${memberDiffs.take(5).join('; ')}',
      );
    }

    return diffs;
  }

  static _ExtractSummary _summarizeExtract(Map<String, Object?> data) {
    final api = data['packageApi'] as Map<String, Object?>? ?? const {};
    final rawIfaces =
        api['interfaceDeclarations'] as List<Object?>? ?? const [];
    final interfacesByName = <String, Map<String, Object?>>{};
    final requiredNames = <String>{};
    for (final raw in rawIfaces) {
      final map = raw as Map<String, Object?>;
      final name = map['name'] as String;
      interfacesByName[name] = map;
      if (map['isRequired'] == true) {
        requiredNames.add(name);
      }
    }

    final rawMissing = data['missingEntryPoints'] as List<Object?>? ?? const [];
    final missing = <String, Set<String>>{};
    for (final raw in rawMissing) {
      final map = raw as Map<String, Object?>;
      missing[map['name'] as String] = _stringSet(map['usages']);
    }

    return _ExtractSummary(
      sets: {
        'interfaces': interfacesByName.keys.toSet(),
        'required': requiredNames,
        'executables': _namedSet(api['executableDeclarations']),
        'fields': _namedSet(api['fieldDeclarations']),
        'typeAliases': _namedSet(api['typeAliasDeclarations']),
      },
      missing: missing,
      interfacesByName: interfacesByName,
    );
  }

  static Set<String> _stringSet(Object? list) {
    if (list is! List<Object?>) return const {};
    return {for (final item in list) item as String};
  }

  static Set<String> _namedSet(Object? list) {
    if (list is! List<Object?>) return const {};
    return {
      for (final item in list) (item as Map<String, Object?>)['name'] as String,
    };
  }

  static Map<T, int> _count<T>(Iterable<T> items) {
    final map = <T, int>{};
    for (final item in items) {
      map[item] = (map[item] ?? 0) + 1;
    }
    return map;
  }

  static bool _mapsEqual<T>(Map<T, int> a, Map<T, int> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static Map<T, int> _subtract<T>(Map<T, int> a, Map<T, int> b) {
    final result = <T, int>{};
    for (final entry in a.entries) {
      final remaining = entry.value - (b[entry.key] ?? 0);
      if (remaining > 0) {
        result[entry.key] = remaining;
      }
    }
    return result;
  }
}

final class _ExtractSummary {
  final Map<String, Set<String>> sets;
  final Map<String, Set<String>> missing;
  final Map<String, Map<String, Object?>> interfacesByName;

  const _ExtractSummary({
    required this.sets,
    required this.missing,
    required this.interfacesByName,
  });
}
