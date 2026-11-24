// ignore_for_file: avoid_print

import 'dart:collection';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/file_system/file_system.dart' hide File;
import 'package:analyzer/file_system/physical_file_system.dart';
import 'package:dart_apitool/api_tool.dart';
import 'package:dart_apitool/src/analyze/api_relevant_elements_collector.dart';
import 'package:dart_apitool/src/analyze/exported_files_collector.dart';
import 'package:dart_apitool/src/model/internal/internal_declaration.dart';
import 'package:dart_apitool/src/model/internal/internal_type_alias_declaration.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lumberdash/lumberdash.dart';
import 'package:path/path.dart' as path;
import 'package:pub_semver/pub_semver.dart';
import 'package:pubspec_parse/pubspec_parse.dart';

import '../model/internal/internal_interface_declaration.dart';
import '../model/internal/internal_executable_declaration.dart';
import '../model/internal/internal_field_declaration.dart';
import '../model/internal/internal_type_usage.dart';
import '../utils/sdk_utils.dart';
import 'constraints/android_platform_constraints_helper.dart';
import 'constraints/ios_platform_contraints_helper.dart';
import 'dependencies/package_dependencies_helper.dart';

part 'package_api_analyzer.freezed.dart';

/// this class analyzes the public package API of a given package ([packagePath])
class PackageApiAnalyzer {
  /// path to the package to analyze
  final String packagePath;
  final bool doAnalyzePlatformConstraints;
  final bool doConsiderNonSrcAsEntryPoints;

  /// the semantics of package API models this analyzer produces.
  /// this set defines what packages can be compared with each other and is the result of the combination of parameters this analyzer was constructed with.
  final semantics = <PackageApiSemantics>{};

  /// constructor
  /// [doAnalyzePlatformConstraints] defines if the platform constraints of the package shall be analyzed.
  /// [doConsiderNonSrcAsEntryPoints] defines if all files that are not in the lib/src subdirectory are considered as entry points. Otherwise only files directly in the lib subdirectory are considered as entry points.
  PackageApiAnalyzer({
    required this.packagePath,
    this.doAnalyzePlatformConstraints = true,
    this.doConsiderNonSrcAsEntryPoints = false,
  }) {
    if (doAnalyzePlatformConstraints) {
      semantics.add(PackageApiSemantics.containsPlatformConstraints);
    }
    _checkProjectPathValidity();
  }

  bool _isPublicEntryPoint(String relativeFilePath) {
    return !relativeFilePath.startsWith('src');
  }

  /// analyzes the configured package and returns a model of its public API
  Future<PackageApi> analyze() async {
    final normalizedAbsoluteProjectPath =
        _getNormalizedAbsolutePath(packagePath);

    final yamlContent =
        await File(path.join(normalizedAbsoluteProjectPath, 'pubspec.yaml'))
            .readAsString();
    final pubSpec = Pubspec.parse(yamlContent);

    final resourceProvider = PhysicalResourceProvider.INSTANCE;

    final normalizedAbsolutePublicEntrypointPath = _getNormalizedAbsolutePath(
        path.join(normalizedAbsoluteProjectPath, 'lib'));

    final contextCollection = _createAnalysisContextCollection(
      path: normalizedAbsoluteProjectPath,
      resourceProvider: resourceProvider,
    );

    final collectedInterfaces = <int?, _InterfaceCollectionResult>{};

    final analyzedFiles = List<_FileToAnalyzeEntry>.empty(growable: true);
    final filesToAnalyze = Queue<_FileToAnalyzeEntry>();
    filesToAnalyze.addAll(
        _findPublicFilesInProject(normalizedAbsolutePublicEntrypointPath));

    final typeHierarchy = TypeHierarchy.empty();

    while (filesToAnalyze.isNotEmpty) {
      final fileToAnalyze = filesToAnalyze.first;
      filesToAnalyze.removeFirst();
      analyzedFiles.add(fileToAnalyze);

      final relativeFilePath = path.relative(fileToAnalyze.filePath,
          from: normalizedAbsolutePublicEntrypointPath);

      try {
        final context = contextCollection.contextFor(fileToAnalyze.filePath);

        final unitResult = await context.currentSession
            .getResolvedUnit(fileToAnalyze.filePath);
        if (unitResult is ResolvedUnitResult) {
          if (!unitResult.isPart) {
            final collector = APIRelevantElementsCollector(
              shownNames: fileToAnalyze.shownNames,
              hiddenNames: fileToAnalyze.hiddenNames,
              rootPath: normalizedAbsoluteProjectPath,
              typeHierarchy: typeHierarchy,
            );
            unitResult.libraryElement.accept(collector);
            final skippedInterfaces = <int>[];
            for (final cd in collector.interfaceDeclarations) {
              if (!collectedInterfaces.containsKey(cd.id)) {
                collectedInterfaces[cd.id] = _InterfaceCollectionResult();
              }
              if (!collectedInterfaces[cd.id]!
                  .interfaceDeclarations
                  .any((cdToCheck) => cdToCheck.id == cd.id)) {
                collectedInterfaces[cd.id]!.interfaceDeclarations.add(cd);
              } else {
                skippedInterfaces.add(cd.id);
              }

              // only register the entry points if the element is collected directly (and not transitively)
              if (collector.directlyCollectedElementIds.contains(cd.id)) {
                // set entry point
                _addEntryPoints<InternalInterfaceDeclaration>(
                  collectedInterfaces[cd.id]!.interfaceDeclarations,
                  cd.id,
                  {
                    if (_isPublicEntryPoint(relativeFilePath)) relativeFilePath,
                    ...fileToAnalyze.exportedBy
                  },
                );
              }
            }
            for (final exd in collector.executableDeclarations) {
              if (skippedInterfaces.contains(exd.parentClassId)) {
                continue;
              }
              if (!collectedInterfaces.containsKey(exd.parentClassId)) {
                collectedInterfaces[exd.parentClassId] =
                    _InterfaceCollectionResult();
              }
              final exdAlreadyExists = collectedInterfaces[exd.parentClassId]!
                  .executableDeclarations
                  .any((element) => element.id == exd.id);
              if (!exdAlreadyExists) {
                collectedInterfaces[exd.parentClassId]!
                    .executableDeclarations
                    .add(exd);
              }
              if (exd.parentClassId == null &&
                  collector.directlyCollectedElementIds.contains(exd.id)) {
                // we only store the entry point on root elements
                // only register the entry points if the element is collected directly (and not transitively)
                _addEntryPoints<InternalExecutableDeclaration>(
                  collectedInterfaces[exd.parentClassId]!
                      .executableDeclarations,
                  exd.id,
                  {
                    if (_isPublicEntryPoint(relativeFilePath)) relativeFilePath,
                    ...fileToAnalyze.exportedBy
                  },
                );
              }
            }
            for (final fd in collector.fieldDeclarations) {
              if (skippedInterfaces.contains(fd.parentClassId)) {
                continue;
              }
              if (!collectedInterfaces.containsKey(fd.parentClassId)) {
                collectedInterfaces[fd.parentClassId] =
                    _InterfaceCollectionResult();
              }
              final fdAlreadyExists = collectedInterfaces[fd.parentClassId]!
                  .fieldDeclarations
                  .any((element) => element.id == fd.id);
              if (!fdAlreadyExists) {
                collectedInterfaces[fd.parentClassId]!
                    .fieldDeclarations
                    .add(fd);
              }
              if (fd.parentClassId == null &&
                  collector.directlyCollectedElementIds.contains(fd.id)) {
                // we only store the entry point on root elements
                // only register the entry points if the element is collected directly (and not transitively)
                _addEntryPoints<InternalFieldDeclaration>(
                  collectedInterfaces[fd.parentClassId]!.fieldDeclarations,
                  fd.id,
                  {
                    if (_isPublicEntryPoint(relativeFilePath)) relativeFilePath,
                    ...fileToAnalyze.exportedBy
                  },
                );
              }
            }
            for (final tad in collector.typeAliasDeclarations) {
              if (skippedInterfaces.contains(tad.parentClassId)) {
                continue;
              }
              if (!collectedInterfaces.containsKey(tad.parentClassId)) {
                collectedInterfaces[tad.parentClassId] =
                    _InterfaceCollectionResult();
              }
              final tadAlreadyExists = collectedInterfaces[tad.parentClassId]!
                  .typeAliasDeclarations
                  .any((element) => element.id == tad.id);
              if (!tadAlreadyExists) {
                collectedInterfaces[tad.parentClassId]!
                    .typeAliasDeclarations
                    .add(tad);
              }
              if (tad.parentClassId == null &&
                  collector.directlyCollectedElementIds.contains(tad.id)) {
                // we only store the entry point on root elements
                // only register the entry points if the element is collected directly (and not transitively)
                _addEntryPoints<InternalTypeAliasDeclaration>(
                  collectedInterfaces[tad.parentClassId]!.typeAliasDeclarations,
                  tad.id,
                  {
                    if (_isPublicEntryPoint(relativeFilePath)) relativeFilePath,
                    ...fileToAnalyze.exportedBy
                  },
                );
              }
            }
            for (final tu in collector.typeUsages.keys) {
              collectedInterfaces[tu]
                  ?.typeUsages
                  .addAll(collector.typeUsages[tu]!);
            }
          }

          final referencedFilesCollector = ExportedFilesCollector();
          unitResult.libraryElement.accept(referencedFilesCollector);
          for (final fileRef in referencedFilesCollector.fileReferences) {
            if (!_isInternalRef(
                originLibrary: fileRef.originLibrary,
                refLibrary: fileRef.referencedLibrary)) {
              continue;
            }
            final relativeUri =
                _getRelativeUriFromLibraryIdentifier(fileRef.uri);
            final referencedFilePath = path.normalize(
                path.join(path.dirname(fileToAnalyze.filePath), relativeUri));
            final analyzeEntry = _FileToAnalyzeEntry(
              filePath: referencedFilePath,
              shownNames: fileRef.shownNames,
              hiddenNames: fileRef.hiddenNames,
              exportedBy: {
                ...fileToAnalyze.exportedBy,
                if (_isPublicEntryPoint(relativeFilePath)) relativeFilePath,
              },
            );
            if (!analyzedFiles.contains(analyzeEntry) &&
                !filesToAnalyze.contains(analyzeEntry)) {
              filesToAnalyze.add(analyzeEntry);
            }
          }
        }
      } on StateError catch (e) {
        logError('Problem parsing $fileToAnalyze: $e');
      }
    }

    final packageInterfaceDeclarations =
        List<InterfaceDeclaration>.empty(growable: true);
    final packageExecutableDeclarations =
        List<ExecutableDeclaration>.empty(growable: true);
    final packageFieldDeclarations =
        List<FieldDeclaration>.empty(growable: true);
    final packageTypeAliasDeclarations =
        List<TypeAliasDeclaration>.empty(growable: true);

    if (!collectedInterfaces.containsKey(null)) {
      collectedInterfaces[null] = _InterfaceCollectionResult();
    }

    // aggregate interface declarations
    for (final interfaceId in collectedInterfaces.keys) {
      final entry = collectedInterfaces[interfaceId]!;
      // for all non-root elements add the fields and executables to its class
      if (entry.interfaceDeclarations.isNotEmpty) {
        assert(entry.interfaceDeclarations.length == 1,
            'We found multiple classes sharing the same classId!');
        final cd = entry.interfaceDeclarations.single;
        cd.executableDeclarations.addAll(entry.executableDeclarations
            .map((e) => e.toExecutableDeclaration()));
        cd.fieldDeclarations
            .addAll(entry.fieldDeclarations.map((e) => e.toFieldDeclaration()));
      } else if (interfaceId != null) {
        // here we collected an element in the context of a class but the class is not available
        // in this case we print a warning and ignore them
        final executableList =
            entry.executableDeclarations.map((e) => e.name).join(', ');
        final fieldList = entry.fieldDeclarations.map((e) => e.name).join(', ');
        final typeAliasList =
            entry.typeAliasDeclarations.map((e) => e.name).join(', ');
        logWarning(
            'We encountered elements that are marked to belong to an interface but the interface is not collected!\nExecutables: $executableList\nFields: $fieldList\nTypeAliases: $typeAliasList');
      }
    }

    // remove collected elements that don't have their class collected (we merged the elements with root already)
    collectedInterfaces.removeWhere(
        (key, value) => key != null && value.interfaceDeclarations.isEmpty);

    _mergeSuperTypes(collectedInterfaces);

    // carry over entry points from typedefs to their aliased types
    _carryOverTypedefEntryPoints(collectedInterfaces);

    // extract package declarations
    for (final classId in collectedInterfaces.keys) {
      final entry = collectedInterfaces[classId]!;
      if (entry.interfaceDeclarations.isEmpty) {
        packageExecutableDeclarations.addAll(entry.executableDeclarations
            .map((e) => e.toExecutableDeclaration()));
        packageFieldDeclarations
            .addAll(entry.fieldDeclarations.map((e) => e.toFieldDeclaration()));
        packageTypeAliasDeclarations.addAll(
            entry.typeAliasDeclarations.map((e) => e.toTypeAliasDeclaration()));
      } else {
        assert(entry.interfaceDeclarations.length == 1,
            'We found multiple classes sharing the same classId!');
        final cd = entry.interfaceDeclarations.single;
        packageInterfaceDeclarations
            .add(cd.toInterfaceDeclaration(typeUsages: entry.typeUsages));
      }
    }

    final normalizedProjectPath = path.normalize(path.absolute(packagePath));
    final androidPlatformConstraints = doAnalyzePlatformConstraints
        ? await AndroidPlatformConstraintsHelper.getAndroidPlatformConstraints(
            packagePath: normalizedProjectPath,
          )
        : null;
    final iosPlatformConstraints = doAnalyzePlatformConstraints
        ? await IOSPlatformConstraintsHelper.getIOSPlatformConstraints(
            packagePath: normalizedProjectPath,
          )
        : null;

    final sdkVersion = pubSpec.environment['sdk'];
    Version? minSdkVersion;
    if (sdkVersion is VersionRange) {
      minSdkVersion = sdkVersion.min;
    } else if (sdkVersion is Version) {
      minSdkVersion = sdkVersion;
    }
    final isFlutter = pubSpec.dependencies.containsKey('flutter');
    final packageDependencies =
        PackageDependenciesHelper.getPackageDependencies(pubSpec);

    return PackageApi(
      packageName: pubSpec.name,
      packageVersion: pubSpec.version?.toString(),
      packagePath: normalizedProjectPath,
      interfaceDeclarations: packageInterfaceDeclarations,
      executableDeclarations: packageExecutableDeclarations,
      fieldDeclarations: packageFieldDeclarations,
      typeAliasDeclarations: packageTypeAliasDeclarations,
      semantics: semantics,
      androidPlatformConstraints: androidPlatformConstraints,
      iosPlatformConstraints: iosPlatformConstraints,
      sdkType: isFlutter ? SdkType.flutter : SdkType.dart,
      minSdkVersion: minSdkVersion ?? Version.none,
      packageDependencies: packageDependencies,
      typeHierarchy: typeHierarchy,
    );
  }

  void _addEntryPoints<TDec extends InternalDeclaration>(
      List<TDec> collectedDeclarations,
      int elementId,
      Set<String> entryPointsToAdd) {
    final existingEntry =
        collectedDeclarations.singleWhere((element) => element.id == elementId);
    existingEntry.entryPoints?.addAll(entryPointsToAdd);
  }

  String _getNormalizedAbsolutePath(String pathToNormalize) {
    return path.normalize(path.absolute(pathToNormalize));
  }

  Iterable<_FileToAnalyzeEntry> _findPublicFilesInProject(
      String normalizedAbsolutePath) {
    if (!Directory(normalizedAbsolutePath).existsSync()) {
      return [];
    }
    final srcPath = path.join(normalizedAbsolutePath, 'src');
    return Directory(normalizedAbsolutePath)
        // if we want to consider all files that are not in the src folder as potential entry points
        // then we have to enable recursion here
        .listSync(recursive: doConsiderNonSrcAsEntryPoints)
        // ignore all files in `src` folder
        .where((file) => !path.isWithin(srcPath, file.path))
        .where((file) => path.extension(file.path) == '.dart')
        .map((file) => _FileToAnalyzeEntry(
              filePath: path.normalize(path.absolute(file.path)),
              exportedBy: {},
            ));
  }

  AnalysisContextCollection _createAnalysisContextCollection({
    required String path,
    ResourceProvider? resourceProvider,
  }) {
    AnalysisContextCollection collection = AnalysisContextCollection(
      includedPaths: <String>[path],
      resourceProvider: resourceProvider ?? PhysicalResourceProvider.INSTANCE,
      sdkPath: findDartSdkPath(),
    );
    return collection;
  }

  String _getRelativeUriFromLibraryIdentifier(String libraryIdentifier) {
    if (!libraryIdentifier.contains('package:')) {
      return libraryIdentifier;
    }
    if (!libraryIdentifier.contains('/')) {
      throw ArgumentError.value(libraryIdentifier, 'libraryIdentifier',
          'Looks like a package (starts with \'package:\' but doesn\'t contain \'/\'');
    }
    return libraryIdentifier.substring(libraryIdentifier.indexOf('/') + 1);
  }

  bool _isInternalRef(
      {required LibraryElement originLibrary,
      required LibraryElement? refLibrary}) {
    if (refLibrary == null) {
      return true;
    }
    final origPackageName = getPackageNameFromLibrary(originLibrary);
    final refPackageName = getPackageNameFromLibrary(refLibrary);

    return origPackageName == refPackageName;
  }

  void _checkProjectPathValidity() {
    final absoluteNormalizedPackagePath =
        path.normalize(path.absolute(packagePath));
    assert(Directory(absoluteNormalizedPackagePath).existsSync(),
        'Given package path doesn\'t exist ($absoluteNormalizedPackagePath)');
    final pubspecPath =
        path.join(absoluteNormalizedPackagePath, 'pubspec.yaml');
    assert(File(pubspecPath).existsSync(),
        'Given package path doesn\'t contain a pubspec.yaml ($absoluteNormalizedPackagePath)');
  }

  void _mergeSuperTypes(
      Map<int?, _InterfaceCollectionResult> collectedInterfaces) {
    final mergedSuperTypeIds = <int>{};
    // we merge all super class elements into the derived classes
    for (final interfaceId in collectedInterfaces.keys) {
      // no class info available for root elements
      if (interfaceId == null) {
        continue;
      }
      final entry = collectedInterfaces[interfaceId]!;
      final interfaceDeclaration = entry.interfaceDeclarations.single;
      mergedSuperTypeIds.addAll(_mergeSuperTypesInto(collectedInterfaces,
          interfaceDeclaration.superClassIds, interfaceDeclaration));
    }
    // now we remove all classes that got merged into their derived classes and are not exported
    for (final mergedSuperTypeId in mergedSuperTypeIds) {
      final entry = collectedInterfaces[mergedSuperTypeId]!;
      final interfaceDeclaration = entry.interfaceDeclarations.single;
      // a merged element can be removed if it is not used as input or output and is unreachable from the outside
      bool isReachable = interfaceDeclaration.entryPoints?.isNotEmpty ?? false;
      bool isInput =
          entry.typeUsages.any((tu) => tu.kind == TypeUsageKind.input);
      bool isOutput =
          entry.typeUsages.any((tu) => tu.kind == TypeUsageKind.output);
      if (!isReachable && !isInput && !isOutput) {
        collectedInterfaces.remove(mergedSuperTypeId);
      }
    }
  }

  List<int> _mergeSuperTypesInto(
      Map<int?, _InterfaceCollectionResult> collectedInterfaces,
      List<int> superTypeIds,
      InternalInterfaceDeclaration target,
      {bool isTransitive = false}) {
    final mergedSuperTypeIds = List<int>.empty(growable: true);
    for (final superClassId in superTypeIds) {
      final superClassEntry = collectedInterfaces[superClassId];
      if (superClassEntry == null) {
        continue;
      }

      // if we are in a transitive merge, we only merge super types that are not merged already.
      // this check can only be done if we are in a transitive merge because the direct merge will contain entries of all direct super types in the superClassIds list.
      if (isTransitive && target.superClassIds.contains(superClassId)) {
        continue;
      }
      // mark the super type as merged
      if (!target.superClassIds.contains(superClassId)) {
        target.superClassIds.add(superClassId);
      }

      mergedSuperTypeIds.add(superClassId);

      final superInterfaceDeclaration =
          superClassEntry.interfaceDeclarations.single;

      // now merge all executable and field declarations into the merge target.
      // constructors don't get merged
      target.executableDeclarations.addAll(superInterfaceDeclaration
          .executableDeclarations
          .where((element) => element.type != ExecutableType.constructor)
          // only executables that are not already declared in the target class get merged
          .where((element) => !target.executableDeclarations
              .any((targetElement) => targetElement.name == element.name)));
      target.fieldDeclarations.addAll(superInterfaceDeclaration
          .fieldDeclarations
          // only fields that are not already declared in the target class get merged
          .where((element) => !target.fieldDeclarations
              .any((targetElement) => targetElement.name == element.name)));

      // for all super types this type has we also merge
      mergedSuperTypeIds.addAll(_mergeSuperTypesInto(
          collectedInterfaces, superInterfaceDeclaration.superClassIds, target,
          isTransitive: true));
    }
    return mergedSuperTypeIds;
  }

  /// Carries over entry points from typedefs to their aliased types.
  ///
  /// When a typedef aliases a private type, the private type should have
  /// the same entry points as the typedef to properly track breaking changes.
  void _carryOverTypedefEntryPoints(
      Map<int?, _InterfaceCollectionResult> collectedInterfaces) {
    // First, collect all typedefs with their entry points
    final typedefsByAliasedType =
        <String, List<InternalTypeAliasDeclaration>>{};

    for (final entry in collectedInterfaces.values) {
      for (final typedef in entry.typeAliasDeclarations) {
        if (typedef.entryPoints?.isNotEmpty == true) {
          final aliasedTypeName = typedef.aliasedTypeName;
          if (!typedefsByAliasedType.containsKey(aliasedTypeName)) {
            typedefsByAliasedType[aliasedTypeName] = [];
          }
          typedefsByAliasedType[aliasedTypeName]!.add(typedef);
        }
      }
    }

    // Then, find matching interface declarations and carry over entry points
    for (final entry in collectedInterfaces.values) {
      for (final interface in entry.interfaceDeclarations) {
        final typedefs = typedefsByAliasedType[interface.name];
        if (typedefs != null) {
          // Collect all entry points from all typedefs that alias this type
          final entryPointsToAdd = <String>{};
          for (final typedef in typedefs) {
            if (typedef.entryPoints != null) {
              entryPointsToAdd.addAll(typedef.entryPoints!);
            }
          }

          // Add the entry points to the aliased type
          if (entryPointsToAdd.isNotEmpty) {
            _addEntryPoints<InternalInterfaceDeclaration>(
                entry.interfaceDeclarations, interface.id, entryPointsToAdd);
          }
        }
      }
    }
  }
}

class _InterfaceCollectionResult {
  final interfaceDeclarations =
      List<InternalInterfaceDeclaration>.empty(growable: true);
  final executableDeclarations =
      List<InternalExecutableDeclaration>.empty(growable: true);
  final fieldDeclarations =
      List<InternalFieldDeclaration>.empty(growable: true);
  final typeAliasDeclarations =
      List<InternalTypeAliasDeclaration>.empty(growable: true);
  final typeUsages = <InternalTypeUsage>{};
}

@freezed
sealed class _FileToAnalyzeEntry with _$FileToAnalyzeEntry {
  const factory _FileToAnalyzeEntry({
    required String filePath,
    @Default([]) List<String> shownNames,
    @Default([]) List<String> hiddenNames,
    required Set<String> exportedBy,
  }) = __FileToAnalyzeEntry;
}
