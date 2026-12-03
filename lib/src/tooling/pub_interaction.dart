import 'dart:io';

import 'package:dart_apitool/src/tooling/dart_interaction.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lumberdash/lumberdash.dart';
import 'package:path/path.dart' as path;
import 'package:pub_semver/pub_semver.dart';
import 'package:pubspec_parse/pubspec_parse.dart';
import 'package:yaml_edit/yaml_edit.dart';
import '../errors/run_dart_error.dart';
import '../utils/utils.dart';
import 'package_tooling.dart';

/// helper class for interactions with pub
abstract class PubInteraction {
  /// installs a package to the pub cache and returns the path to it throws [RunDartError] on failure
  /// if no [version] is provided dart will decide what version to use ("the best of all known versions")
  static Future<String> installPackageToCache(
    String packageName,
    String? version, {
    StdoutSession? stdoutSession,
  }) async {
    await DartInteraction.runDartCommand(
      args: [
        'pub',
        'cache',
        'add',
        packageName,
        if (version != null) '-v $version',
      ],
      stdoutSession: stdoutSession,
    );
    if (version == null) {
      await stdoutSession?.writeln(
        'No version for $packageName specified, using latest version',
      );
      final latestVersion = getLatestVersionInCacheFor(packageName);
      version = latestVersion.toString();
      await stdoutSession?.writeln('Using version $version');
    }
    return getPackagePathInCache(packageName, version);
  }

  @visibleForTesting
  static Future<bool> removePackageFromCache(
    String packageName,
    String version,
  ) async {
    try {
      final directory = Directory(getPackagePathInCache(packageName, version));
      if (!await directory.exists()) {
        return true;
      }
      await directory.delete();
    } catch (error) {
      return false;
    }
    return true;
  }

  /// gets the pub cache directory
  static String get pubCacheDir {
    String? cacheDir = Platform.environment['PUB_CACHE'];
    if (cacheDir == null) {
      if (Platform.isWindows) {
        cacheDir = path.join(
          Platform.environment['LOCALAPPDATA']!,
          'Pub',
          'Cache',
        );
      } else {
        cacheDir = path.join(Platform.environment['HOME']!, '.pub-cache');
      }
    }
    return cacheDir;
  }

  static Version getLatestVersionInCacheFor(String packageName) {
    final allVersions = getAllPackageVersionsForPackageInCache(packageName);
    final versions = allVersions.keys.toList(growable: false);
    if (versions.isEmpty) {
      throw RunDartError('No version of $packageName found');
    }

    return versions.reduce((v1, v2) => v1 > v2 ? v1 : v2);
  }

  static Map<Version, String> getAllPackageVersionsForPackageInCache(
    String packageName,
  ) {
    final cacheDir = pubCacheDir;
    final hostedDir = path.join(cacheDir, 'hosted');

    final versions = <Version, String>{};

    final repositoryDirs = Directory(
      hostedDir,
    ).listSync().whereType<Directory>().toList();

    for (final repositoryDir in repositoryDirs) {
      for (final potentialPackageDir
          in repositoryDir.listSync().whereType<Directory>()) {
        final packageDirName = path.basename(potentialPackageDir.path);

        if (!packageDirName.startsWith('$packageName-')) {
          continue;
        }

        final versionPart = packageDirName.substring(packageName.length + 1);

        final version = Version.parse(versionPart);
        versions[version] = potentialPackageDir.path;
      }
    }
    return versions;
  }

  /// returns the cache path of a package with the given [packageName] and [version]
  /// if [version] is null the latest version is used
  static String getPackagePathInCache(String packageName, String? version) {
    version ??= getLatestVersionInCacheFor(packageName).toString();

    String? findHostedDirectory(List<String> hostedUrls) {
      for (final hostedUrl in hostedUrls) {
        final packagePath = path.join(hostedUrl, '$packageName-$version');
        if (Directory(packagePath).existsSync()) {
          return packagePath;
        }
      }
      return null;
    }

    final cacheDir = pubCacheDir;
    final hostedDir = path.join(cacheDir, 'hosted');
    List<String> hostedDirs = [];

    if (Directory(hostedDir).existsSync()) {
      Directory(hostedDir).listSync().map((entity) => entity.path).forEach((
        path,
      ) {
        if (Directory(path).existsSync()) {
          hostedDirs.add(path);
        }
      });
    }

    final envHostedUrl = Platform.environment['PUB_HOSTED_URL'];
    final envHosted = envHostedUrl == null
        ? null
        : Uri.parse(envHostedUrl).host;

    final List<String> hostPriorities = [
      // first check PUB_HOSTED_URL from environment variable if set
      if (envHosted != null) envHosted,
      // Flutter 3.7 changed the name of the pub.dev directory => first test the old one, then the new one
      'pub.dartlang.org',
      'pub.dev',
    ];

    for (final hostPriority in hostPriorities) {
      final matchingHostedDirs = hostedDirs
          .where((dir) => dir.startsWith(hostPriority))
          .toList();
      final foundPackagePath = findHostedDirectory(matchingHostedDirs);
      if (foundPackagePath != null) {
        return foundPackagePath;
      }
    }
    return findHostedDirectory(hostedDirs)!;
  }

  /// runs pub get in the given [packageDirectory]
  /// depending or the package either `dart` or `flutter` is executed
  static Future runPubGet(
    String packageDirectory, {
    StdoutSession? stdoutSession,
    bool forceUseFlutterTool = false,
  }) async {
    return DartInteraction.runDartOrFlutterCommand(
      packageDirectory,
      args: ['pub', 'get'],
      stdoutSession: stdoutSession,
      forceUseFlutterTool: forceUseFlutterTool,
    );
  }

  /// runs pub get indirectly by creating a temporary package that refers to [forDirectory] and copying the result back
  static Future runPubGetIndirectly(
    String forDirectory, {
    required StdoutSession stdoutSession,
    bool forceUseFlutterTool = false,
  }) async {
    final forDirectoryPubspecPath = path.join(forDirectory, 'pubspec.yaml');
    final forDirectoryPubspecFile = File(forDirectoryPubspecPath);
    final originalPubspecContent = forDirectoryPubspecFile.readAsStringSync();
    final forDirectoryPubspec = Pubspec.parse(originalPubspecContent);
    final packageName = forDirectoryPubspec.name;
    final isFlutter = PackageTooling.isFlutterPackage(forDirectoryPubspec);

    final tempDirectory = Directory.systemTemp.createTempSync();
    final tempPackagePath = path.join(tempDirectory.path, 'temp_package');
    final tempPackagePubspecPath = path.join(tempPackagePath, 'pubspec.yaml');
    Directory(tempPackagePath).createSync(recursive: true);
    File(tempPackagePubspecPath).writeAsStringSync(
      tempPackagePubspec(
        packageName: packageName,
        packagePath: forDirectory,
        isFlutter: isFlutter,
      ),
    );
    var rewrotePubspec = false;
    try {
      if (_needsPubGetCompatiblePubspec(forDirectoryPubspec)) {
        // Some historic pub packages cannot be resolved by a modern SDK because
        // their original SDK lower bound is pre-null-safety. Loosen only the temp
        // copy used for dependency resolution; restore it before analysis so API
        // metadata and dependency diffs still reflect the real package pubspec.
        await _writePubGetCompatiblePubspec(
          forDirectoryPubspecFile,
          originalPubspecContent,
          forDirectoryPubspec,
        );
        rewrotePubspec = true;
      }
      try {
        await DartInteraction.runDartOrFlutterCommand(
          tempPackagePath,
          args: ['pub', 'get'],
          stdoutSession: stdoutSession,
          forceUseFlutterTool: forceUseFlutterTool,
        );
      } on RunDartError catch (error) {
        if (rewrotePubspec || !isVersionSolvingFailure(error)) {
          rethrow;
        }
        // Fallback: if strict dependency constraints fail to solve (e.g. a
        // null-safe `<3.0.0` package whose dependencies only resolve to
        // pre-null-safety versions), loosen hosted constraints and retry once.
        const fallbackMessage =
            'pub get failed due to version solving; retrying with loosened '
            'dependency constraints.';
        logWarning(fallbackMessage, extras: {'error': error.message});
        await stdoutSession.writeln(fallbackMessage);
        await _writePubGetCompatiblePubspec(
          forDirectoryPubspecFile,
          originalPubspecContent,
          forDirectoryPubspec,
        );
        rewrotePubspec = true;
        try {
          await DartInteraction.runDartOrFlutterCommand(
            tempPackagePath,
            args: ['pub', 'get'],
            stdoutSession: stdoutSession,
            forceUseFlutterTool: forceUseFlutterTool,
          );
        } on RunDartError catch (retryError) {
          throw combinedFallbackError(error, retryError);
        }
      }
      await DartInteraction.transferPackageConfig(
        fromPackage: tempPackagePath,
        toPackage: forDirectory,
        stdoutSession: stdoutSession,
        packageNameReplacementInfo: (
          oldPackageName: 'temp_package',
          newPackageName: packageName,
        ),
      );
    } finally {
      if (rewrotePubspec) {
        await forDirectoryPubspecFile.writeAsString(originalPubspecContent);
      }
      await Directory(tempDirectory.path).delete(recursive: true);
    }
  }

  /// The pubspec of the temporary package that depends on the package at
  /// [packagePath] to resolve its dependencies.
  ///
  /// The package is also added as a dependency override, so that its own
  /// dependencies can depend back on it (e.g. `dio` and `dio_web_adapter`)
  /// without requiring it from a hosted source.
  @visibleForTesting
  static String tempPackagePubspec({
    required String packageName,
    required String packagePath,
    required bool isFlutter,
  }) {
    final flutterDependency = isFlutter
        ? '''
  flutter:
    sdk: flutter
'''
        : '';
    return '''
name: temp_package
version: 0.0.1
publish_to: none

environment:
  sdk: '>=3.5.0 <4.0.0'

dependencies:
  $packageName:
    path: $packagePath
$flutterDependency
dependency_overrides:
  $packageName:
    path: $packagePath
''';
  }

  /// The exit code `dart pub` and `flutter pub` use for version solving
  /// failures. Unavailable packages also report "version solving failed", but
  /// exit with 69, and loosening constraints cannot fix them.
  static const _versionSolvingFailedExitCode = 1;

  @visibleForTesting
  static bool isVersionSolvingFailure(RunDartError error) =>
      error.exitCode == _versionSolvingFailedExitCode &&
      error.message.toLowerCase().contains('version solving failed');

  /// The error to report if `pub get` failed with both the package's own and
  /// the loosened dependency constraints.
  @visibleForTesting
  static RunDartError combinedFallbackError(
    RunDartError strictError,
    RunDartError retryError,
  ) => RunDartError(
    'pub get failed with the package\'s dependency constraints:\n'
    '${strictError.message}\n'
    'Retrying with loosened dependency constraints failed as well:\n'
    '${retryError.message}',
    exitCode: retryError.exitCode,
  );

  static bool _needsPubGetCompatiblePubspec(Pubspec pubspec) {
    final sdkConstraint = pubspec.environment['sdk'];
    if (sdkConstraint == null) {
      return false;
    }
    final currentSdkVersion = Version.parse(Platform.version.split(' ').first);
    var effectiveConstraint = sdkConstraint;
    // Dart 3 resolves a null safe package with an upper bound of `<3.0.0` as
    // if it was `<4.0.0`. Loosening its dependencies would only resolve other
    // versions of them than the package can be used with.
    if (sdkConstraint case VersionRange(
      :final min?,
      :final max?,
      includeMax: false,
    )) {
      final isNullSafe = Version(min.major, min.minor, 0) >= Version(2, 12, 0);
      final endsAtDart3 =
          Version(max.major, max.minor, max.patch) == Version(3, 0, 0);
      if (isNullSafe && endsAtDart3) {
        effectiveConstraint = VersionRange(
          min: min,
          includeMin: sdkConstraint.includeMin,
          max: Version(4, 0, 0),
          includeMax: false,
        );
      }
    }
    return !effectiveConstraint.allows(currentSdkVersion);
  }

  static Future<void> _writePubGetCompatiblePubspec(
    File pubspecFile,
    String pubspecContent,
    Pubspec pubspec,
  ) async {
    // Keep path/git/sdk dependencies intact. Hosted constraints can be relaxed
    // safely because this pub get only creates package_config.json.
    final editor = YamlEditor(pubspecContent);
    editor.update(['environment', 'sdk'], '>=2.12.0 <4.0.0');
    for (final section in ['dependencies', 'dev_dependencies']) {
      final dependencies = section == 'dependencies'
          ? pubspec.dependencies
          : pubspec.devDependencies;
      for (final entry in dependencies.entries) {
        if (entry.value is HostedDependency) {
          editor.update([section, entry.key], 'any');
        }
      }
    }
    await pubspecFile.writeAsString(editor.toString());
  }
}
