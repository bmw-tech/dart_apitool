import 'dart:io';

import 'package:path/path.dart' as p;

/// Checks whether [candidatePath] looks like a valid Dart SDK root directory.
bool isValidDartSdkPath(String candidatePath) {
  if (candidatePath.isEmpty) return false;
  final hasLibrariesJson =
      File(p.join(candidatePath, 'lib', 'libraries.json')).existsSync();
  final hasAllowedExperiments = File(
    p.join(candidatePath, 'lib', '_internal', 'allowed_experiments.json'),
  ).existsSync();
  final hasDartBin = File(
    p.join(candidatePath, 'bin', Platform.isWindows ? 'dart.exe' : 'dart'),
  ).existsSync();
  final hasVersion = File(p.join(candidatePath, 'version')).existsSync();

  return (hasLibrariesJson || hasAllowedExperiments) &&
      (hasDartBin || hasVersion);
}

bool _isDartVmExecutable(String executablePath) {
  if (executablePath.isEmpty) return false;
  final name = p.basename(executablePath).toLowerCase();
  return name == (Platform.isWindows ? 'dart.exe' : 'dart');
}

String? _sdkPathFromDartExecutable(String executablePath) {
  if (executablePath.isEmpty) return null;
  String resolved = executablePath;
  final file = File(executablePath);
  if (file.existsSync()) {
    try {
      resolved = file.resolveSymbolicLinksSync();
    } on FileSystemException {
      resolved = executablePath;
    }
  }

  final candidateSdk = p.dirname(p.dirname(resolved));
  if (isValidDartSdkPath(candidateSdk)) {
    return p.normalize(p.absolute(candidateSdk));
  }

  // Flutter wrapper (`flutter/bin/dart` -> `flutter/bin/cache/dart-sdk`)
  final flutterCacheSdk = p.join(
    candidateSdk,
    'bin',
    'cache',
    'dart-sdk',
  );
  if (isValidDartSdkPath(flutterCacheSdk)) {
    return p.normalize(p.absolute(flutterCacheSdk));
  }

  return null;
}

/// Locates the Dart SDK root directory across JIT and AOT (`dart install`,
/// `dart compile exe`) environments.
///
/// Probes in order:
/// 1. [Platform.resolvedExecutable] when running under the JIT `dart` VM
/// 2. `DART_ROOT` and `DART_SDK` environment variables
/// 3. `PATH` lookup for `dart` (resolving symlinks and Flutter cache layouts)
/// 4. `FLUTTER_ROOT/bin/cache/dart-sdk`
String? findDartSdkPath({
  Map<String, String>? environment,
  String? resolvedExecutable,
}) {
  final env = environment ?? Platform.environment;

  // 1. Active JIT Dart VM executable (authoritative so fvm/Flutter Dart wins
  // over global DART_SDK environment variables).
  final exePath = resolvedExecutable ?? Platform.resolvedExecutable;
  if (_isDartVmExecutable(exePath)) {
    final exeSdk = _sdkPathFromDartExecutable(exePath);
    if (exeSdk != null) {
      return exeSdk;
    }
  }

  // 2. Explicit SDK environment overrides
  for (final key in const ['DART_ROOT', 'DART_SDK']) {
    final value = env[key];
    if (value != null && isValidDartSdkPath(value)) {
      return p.normalize(p.absolute(value));
    }
  }

  // 3. PATH traversal (handles standalone AOT binaries / `dart install`)
  for (final candidateExe in _executablePathsFromEnv('dart', env)) {
    final file = File(candidateExe);
    if (!file.existsSync()) continue;

    final candidateSdk = _sdkPathFromDartExecutable(candidateExe);
    if (candidateSdk != null) {
      return candidateSdk;
    }
  }

  // 4. FLUTTER_ROOT fallback
  final flutterRoot = env['FLUTTER_ROOT'];
  if (flutterRoot != null && flutterRoot.isNotEmpty) {
    final flutterSdk = p.join(flutterRoot, 'bin', 'cache', 'dart-sdk');
    if (isValidDartSdkPath(flutterSdk)) {
      return p.normalize(p.absolute(flutterSdk));
    }
  }

  return null;
}

/// Locates the `dart` CLI executable across JIT and AOT environments.
String? findDartExecutablePath({
  Map<String, String>? environment,
  String? resolvedExecutable,
}) {
  final exePath = resolvedExecutable ?? Platform.resolvedExecutable;
  if (_isDartVmExecutable(exePath)) {
    return p.normalize(p.absolute(exePath));
  }

  final env = environment ?? Platform.environment;
  final sdk = findDartSdkPath(
    environment: env,
    resolvedExecutable: exePath,
  );
  if (sdk != null) {
    final exe = p.join(sdk, 'bin', Platform.isWindows ? 'dart.exe' : 'dart');
    if (File(exe).existsSync()) {
      return p.normalize(p.absolute(exe));
    }
  }

  for (final candidate in _executablePathsFromEnv('dart', env)) {
    if (File(candidate).existsSync()) {
      return p.normalize(p.absolute(candidate));
    }
  }

  return null;
}

Iterable<String> _executablePathsFromEnv(
  String executableName,
  Map<String, String> env,
) sync* {
  final pathEnv = env['PATH'] ?? env['Path'];
  if (pathEnv == null || pathEnv.isEmpty) return;

  final separator = Platform.isWindows ? ';' : ':';
  final extensions = Platform.isWindows
      ? (env['PATHEXT']?.split(';').where((e) => e.isNotEmpty).toList() ??
          const ['.exe', '.bat', '.cmd', ''])
      : const [''];

  for (final entry in pathEnv.split(separator)) {
    var cleanEntry = entry.trim();
    if (cleanEntry.startsWith('"') &&
        cleanEntry.endsWith('"') &&
        cleanEntry.length >= 2) {
      cleanEntry = cleanEntry.substring(1, cleanEntry.length - 1);
    }
    if (cleanEntry.isEmpty) continue;
    for (final ext in extensions) {
      yield p.join(cleanEntry, '$executableName$ext');
    }
  }
}
