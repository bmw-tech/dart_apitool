part of '../api_summary_package_api_adapter.dart';

final class _ApiSummaryModelAdapter {
  final String packageName;
  final String packagePath;
  final bool doConsiderNonSrcAsEntryPoints;
  Map<String, List<_DeclarationKey>> _localTypeAliasesByName = const {};
  Map<_DeclarationKey, api_summary.ApiType> _typeAliasTargets = const {};

  /// All classes, enums and mixins of the summary, including referenced ones.
  final _classLikeDeclarations =
      <_DeclarationKey, ({api_summary.ApiClass declaration, bool isEnum})>{};
  final _allSuperTypesByKey = <_DeclarationKey, List<api_summary.ApiType>>{};

  _ApiSummaryModelAdapter({
    required this.packageName,
    required this.packagePath,
    required this.doConsiderNonSrcAsEntryPoints,
  });

  _AdaptedApiSummary adapt(api_summary.ApiSummary summary) {
    final typeHierarchy = TypeHierarchy.empty();
    final interfaceDrafts = <_DeclarationKey, _InterfaceDraft>{};
    final rootExecutables = <_DeclarationKey, ExecutableDeclaration>{};
    final rootFieldAccumulators = <_DeclarationKey, _FieldAccumulator>{};
    final rootTypeAliases = <_DeclarationKey, TypeAliasDeclaration>{};
    final rootTypeAliasTargets = <_DeclarationKey, api_summary.ApiType>{};
    final hasSinglePublicEntrypoint =
        summary.libraries.where(_isConsideredEntrypointLibrary).length == 1;
    final experimentalEntryPoints = {
      for (final library in summary.libraries.where(
        (library) => library.isExperimental,
      ))
        ..._entryPointsForLibrary(
          library,
          hasSinglePublicEntrypoint: hasSinglePublicEntrypoint,
        ),
    };
    // Declarations only reachable through `@experimental` entry points are
    // experimental, even if they are not annotated themselves.
    bool isExperimentalOnly(Set<String>? entryPoints) =>
        entryPoints != null &&
        entryPoints.isNotEmpty &&
        entryPoints.every(experimentalEntryPoints.contains);

    for (final library in summary.libraries) {
      for (final (declarations, isEnum) in [
        (library.classes, false),
        (library.enums, true),
        (library.mixins, false),
      ]) {
        for (final declaration in declarations) {
          _classLikeDeclarations.putIfAbsent(
            _DeclarationKey(
              name: declaration.name,
              libraryUri: _declarationLibraryUri(declaration, library.uri),
            ),
            () => (declaration: declaration, isEnum: isEnum),
          );
        }
      }
    }

    for (final library in summary.libraries) {
      for (final declaration in [
        ...library.classes,
        ...library.enums,
        ...library.mixins,
      ]) {
        final declarationLibraryUri = _declarationLibraryUri(
          declaration,
          library.uri,
        );
        final relativePath = _relativePathFromLibraryUri(declarationLibraryUri);
        final key = _DeclarationKey(
          name: declaration.name,
          libraryUri: declarationLibraryUri,
        );
        final draft = _adaptClassLikeDeclaration(
          declaration: declaration,
          relativePath: relativePath,
          libraryUri: declarationLibraryUri,
          entryPoints: _entryPointsForDeclaration(
            declaration,
            library,
            hasSinglePublicEntrypoint: hasSinglePublicEntrypoint,
          ),
          typeHierarchy: typeHierarchy,
        );
        if (declaration.status == api_summary.ApiDeclarationStatus.referenced) {
          continue;
        }
        _addInterfaceDraft(interfaceDrafts, key, draft);
      }

      for (final declaration in library.extensions) {
        final declarationLibraryUri = _declarationLibraryUri(
          declaration,
          library.uri,
        );
        final relativePath = _relativePathFromLibraryUri(declarationLibraryUri);
        final key = _DeclarationKey(
          name: declaration.name,
          libraryUri: declarationLibraryUri,
        );
        final draft = _adaptExtensionDeclaration(
          declaration: declaration,
          relativePath: relativePath,
          libraryUri: declarationLibraryUri,
          entryPoints: _entryPointsForDeclaration(
            declaration,
            library,
            hasSinglePublicEntrypoint: hasSinglePublicEntrypoint,
          ),
          typeHierarchy: typeHierarchy,
        );
        if (declaration.status == api_summary.ApiDeclarationStatus.referenced) {
          continue;
        }
        _addInterfaceDraft(interfaceDrafts, key, draft);
      }

      for (final declaration in library.extensionTypes) {
        final declarationLibraryUri = _declarationLibraryUri(
          declaration,
          library.uri,
        );
        final relativePath = _relativePathFromLibraryUri(declarationLibraryUri);
        final key = _DeclarationKey(
          name: declaration.name,
          libraryUri: declarationLibraryUri,
        );
        final draft = _adaptExtensionTypeDeclaration(
          declaration: declaration,
          relativePath: relativePath,
          libraryUri: declarationLibraryUri,
          entryPoints: _entryPointsForDeclaration(
            declaration,
            library,
            hasSinglePublicEntrypoint: hasSinglePublicEntrypoint,
          ),
          typeHierarchy: typeHierarchy,
        );
        if (declaration.status == api_summary.ApiDeclarationStatus.referenced) {
          continue;
        }
        _addInterfaceDraft(interfaceDrafts, key, draft);
      }

      for (final declaration in library.functions) {
        if (declaration.status == api_summary.ApiDeclarationStatus.referenced) {
          continue;
        }
        final declarationLibraryUri = _declarationLibraryUri(
          declaration,
          library.uri,
        );
        final relativePath = _relativePathFromLibraryUri(declarationLibraryUri);
        final key = _DeclarationKey(
          name: declaration.name,
          libraryUri: declarationLibraryUri,
        );
        final entryPoints = _entryPointsForDeclaration(
          declaration,
          library,
          hasSinglePublicEntrypoint: hasSinglePublicEntrypoint,
        );
        if (_isFieldLikeExecutable(declaration.kind)) {
          final fieldName = _fieldNameForExecutable(declaration.name);
          final fieldKey = _DeclarationKey(
            name: fieldName,
            libraryUri: declarationLibraryUri,
          );
          rootFieldAccumulators
              .putIfAbsent(
                fieldKey,
                () => _FieldAccumulator(
                  name: fieldName,
                  relativePath: relativePath,
                  entryPoints: {...entryPoints},
                ),
              )
              .addExecutable(declaration);
          rootFieldAccumulators[fieldKey]!.entryPoints.addAll(entryPoints);
          continue;
        }
        final executable = _adaptExecutableDeclaration(
          declaration: declaration,
          relativePath: relativePath,
          entryPoints: entryPoints,
        );
        rootExecutables.update(
          key,
          (existing) => _mergeExecutableDeclaration(existing, executable),
          ifAbsent: () => executable,
        );
      }

      for (final declaration in library.typeAliases) {
        if (declaration.status == api_summary.ApiDeclarationStatus.referenced) {
          continue;
        }
        final declarationLibraryUri = _declarationLibraryUri(
          declaration,
          library.uri,
        );
        final relativePath = _relativePathFromLibraryUri(declarationLibraryUri);
        final key = _DeclarationKey(
          name: declaration.name,
          libraryUri: declarationLibraryUri,
        );
        final typeAlias = TypeAliasDeclaration(
          name: declaration.name,
          aliasedTypeName: _renderType(declaration.aliasedType),
          isDeprecated: declaration.isDeprecated,
          isExperimental: declaration.isExperimental,
          entryPoints: _entryPointsForDeclaration(
            declaration,
            library,
            hasSinglePublicEntrypoint: hasSinglePublicEntrypoint,
          ),
          relativePath: relativePath,
        );
        rootTypeAliases.update(
          key,
          (existing) => _mergeTypeAliasDeclaration(existing, typeAlias),
          ifAbsent: () => typeAlias,
        );
        rootTypeAliasTargets[key] = declaration.aliasedType;
      }
    }

    final flattenedInterfaceDrafts = _flattenInheritedMembers(interfaceDrafts);

    final localDeclarationsByName = <String, List<_DeclarationKey>>{};
    for (final key in flattenedInterfaceDrafts.keys) {
      localDeclarationsByName.putIfAbsent(key.name, () => []).add(key);
    }
    _localTypeAliasesByName = <String, List<_DeclarationKey>>{};
    for (final key in rootTypeAliases.keys) {
      _localTypeAliasesByName.putIfAbsent(key.name, () => []).add(key);
    }
    _typeAliasTargets = rootTypeAliasTargets;

    // A public type alias is also a public way to reach its aliased interface.
    final interfaceDraftsWithAliasEntrypoints =
        <_DeclarationKey, _InterfaceDraft>{
          for (final entry in flattenedInterfaceDrafts.entries)
            entry.key: entry.value,
        };
    for (final typeAliasEntry in rootTypeAliases.entries.where(
      (entry) => (entry.value.entryPoints ?? const {}).isNotEmpty,
    )) {
      final aliasedType = rootTypeAliasTargets[typeAliasEntry.key];
      if (aliasedType == null) {
        continue;
      }
      final resolvedKey = _resolveDeclarationKey(
        typeName: _renderType(aliasedType),
        typeFullLibraryName: _libraryUriFromType(aliasedType),
        localDeclarationsByName: localDeclarationsByName,
        interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
      );
      if (resolvedKey == null) {
        continue;
      }
      final draft = interfaceDraftsWithAliasEntrypoints[resolvedKey];
      if (draft == null) {
        continue;
      }
      interfaceDraftsWithAliasEntrypoints[resolvedKey] = draft.withEntryPoints({
        ...draft.entryPoints,
        ...?typeAliasEntry.value.entryPoints,
      });
    }

    final typeUsagesByDeclaration = <_DeclarationKey, Set<TypeUsage>>{};

    // Type usages are a dart_apitool concept, so they are reconstructed from
    // the already summarized signatures instead of asking analyzer again.
    final draftsWithRecordedUsages = <_DeclarationKey>{};
    final baseDraftsWithRecordedUsages = <_DeclarationKey>{};
    void recordDraftTypeUsages(
      _DeclarationKey key,
      _InterfaceDraft draft, {
      bool isBaseType = false,
    }) {
      if (!(isBaseType
              ? baseDraftsWithRecordedUsages
              : draftsWithRecordedUsages)
          .add(key)) {
        return;
      }
      final draftName = _qualifiedElementName(draft.libraryUri, [draft.name]);
      for (final baseType in draft.baseTypes) {
        _recordTypeUsage(
          apiType: baseType,
          localDeclarationsByName: localDeclarationsByName,
          interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
          typeUsagesByDeclaration: typeUsagesByDeclaration,
          kind: TypeUsageKind.hierarchy,
          referringElementName: draftName,
          referringLibraryUri: draft.libraryUri,
        );
      }
      for (final executable in draft.sourceExecutables) {
        // A base type contributes its members to the API, but not its
        // constructors.
        if (isBaseType &&
            executable.declaration.kind ==
                api_summary.ApiExecutableKind.constructor) {
          continue;
        }
        _recordExecutableTypeUsages(
          declaration: executable.declaration,
          localDeclarationsByName: localDeclarationsByName,
          interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
          typeUsagesByDeclaration: typeUsagesByDeclaration,
          // An inherited member is named after the type that declares it.
          referringElementName:
              _qualifiedElementName(executable.ownerLibraryUri, [
                executable.ownerName,
                _fieldNameForExecutable(executable.declaration.name),
              ]),
          isVisibleForTesting: executable.declaration.isVisibleForTesting,
          referringLibraryUri: executable.ownerLibraryUri,
        );
      }
      if (draft.extraHierarchyType != null) {
        _recordTypeUsage(
          apiType: draft.extraHierarchyType!,
          localDeclarationsByName: localDeclarationsByName,
          interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
          typeUsagesByDeclaration: typeUsagesByDeclaration,
          kind: TypeUsageKind.hierarchy,
          referringElementName: draftName,
          referringLibraryUri: draft.libraryUri,
        );
      }
      for (final baseType in [...draft.baseTypes, ...draft.mixedInTypes]) {
        final baseKey = _resolveDeclarationKey(
          typeName: _renderType(baseType),
          typeFullLibraryName: _libraryUriFromType(baseType),
          localDeclarationsByName: localDeclarationsByName,
          interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
        );
        if (baseKey != null) {
          recordDraftTypeUsages(
            baseKey,
            interfaceDraftsWithAliasEntrypoints[baseKey]!,
            isBaseType: true,
          );
        }
      }
    }

    for (final entry in interfaceDraftsWithAliasEntrypoints.entries.where(
      (entry) => entry.value.entryPoints.isNotEmpty,
    )) {
      recordDraftTypeUsages(entry.key, entry.value);
    }

    for (final executable in rootExecutables.values.where(
      (declaration) => (declaration.entryPoints ?? const {}).isNotEmpty,
    )) {
      _recordExecutableTypeUsagesFromExecutableModel(
        declaration: executable,
        localDeclarationsByName: localDeclarationsByName,
        interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
        typeUsagesByDeclaration: typeUsagesByDeclaration,
        referringLibraryUri: _packageLibraryUri(executable.relativePath),
      );
    }
    final rootFields = rootFieldAccumulators.values
        .map((field) => field.build())
        .toList();
    for (final field in rootFields.where(
      (declaration) => (declaration.entryPoints ?? const {}).isNotEmpty,
    )) {
      _recordTypeUsageByName(
        typeName: field.typeName,
        typeFullLibraryName: field.typeFullLibraryName,
        localDeclarationsByName: localDeclarationsByName,
        interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
        typeUsagesByDeclaration: typeUsagesByDeclaration,
        kind: TypeUsageKind.output,
        referringElementName: _qualifiedElementName(
          _packageLibraryUri(field.relativePath),
          [field.name],
        ),
        referringLibraryUri: _packageLibraryUri(field.relativePath),
      );
      if (field.isWriteable) {
        _recordTypeUsageByName(
          typeName: field.typeName,
          typeFullLibraryName: field.typeFullLibraryName,
          localDeclarationsByName: localDeclarationsByName,
          interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
          typeUsagesByDeclaration: typeUsagesByDeclaration,
          kind: TypeUsageKind.input,
          referringElementName: _qualifiedElementName(
            _packageLibraryUri(field.relativePath),
            [field.name],
          ),
          referringLibraryUri: _packageLibraryUri(field.relativePath),
        );
      }
    }
    for (final typeAliasEntry in rootTypeAliases.entries.where(
      (entry) => (entry.value.entryPoints ?? const {}).isNotEmpty,
    )) {
      final typeAlias = typeAliasEntry.value;
      final aliasedType = rootTypeAliasTargets[typeAliasEntry.key];
      if (aliasedType == null) {
        continue;
      }
      _recordTypeUsage(
        apiType: aliasedType,
        localDeclarationsByName: localDeclarationsByName,
        interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
        typeUsagesByDeclaration: typeUsagesByDeclaration,
        kind: TypeUsageKind.hierarchy,
        referringElementName: _qualifiedElementName(
          _packageLibraryUri(typeAlias.relativePath),
          [typeAlias.name],
        ),
        referringLibraryUri: _packageLibraryUri(typeAlias.relativePath),
      );
    }

    // Existing diff semantics treat an input-position type as accepting any of
    // its base types too. Keep propagating that through the summarized hierarchy.
    // Usages a type only has because one of its subtypes is an input.
    final usagesViaSubtypes = <_DeclarationKey, Set<TypeUsage>>{};
    // An interface is not part of a signature just because one of its
    // subtypes is.
    bool isPartOfSignature(MapEntry<_DeclarationKey, _InterfaceDraft> entry) {
      final usages = typeUsagesByDeclaration[entry.key] ?? const <TypeUsage>{};
      return usages
          .difference(usagesViaSubtypes[entry.key] ?? const {})
          .any((usage) => usage.kind != TypeUsageKind.hierarchy);
    }

    var propagatedInputToBaseTypes = true;
    while (propagatedInputToBaseTypes) {
      propagatedInputToBaseTypes = false;
      for (final entry in interfaceDraftsWithAliasEntrypoints.entries) {
        final usages =
            typeUsagesByDeclaration[entry.key] ?? const <TypeUsage>{};
        // A hidden interface that is part of a public signature exposes the
        // types of its own members as well.
        if (!draftsWithRecordedUsages.contains(entry.key) &&
            isPartOfSignature(entry)) {
          recordDraftTypeUsages(entry.key, entry.value);
          propagatedInputToBaseTypes = true;
        }
        if (!usages.any((usage) => usage.kind == TypeUsageKind.input)) {
          continue;
        }
        final usageCountBefore = _typeUsageCount(typeUsagesByDeclaration);
        final baseTypeUsages = <_DeclarationKey, Set<TypeUsage>>{};
        for (final baseType in entry.value.baseTypes) {
          // Only the base type itself accepts the input, not its type
          // arguments.
          _recordTypeUsageByName(
            typeName: _renderType(baseType),
            typeFullLibraryName: _libraryUriFromType(baseType),
            localDeclarationsByName: localDeclarationsByName,
            interfaceDrafts: interfaceDraftsWithAliasEntrypoints,
            typeUsagesByDeclaration: baseTypeUsages,
            kind: TypeUsageKind.input,
            referringElementName: _qualifiedElementName(
              entry.value.libraryUri,
              [entry.value.name],
            ),
            referringLibraryUri: entry.value.libraryUri,
          );
        }
        for (final MapEntry(:key, :value) in baseTypeUsages.entries) {
          final knownUsages = typeUsagesByDeclaration.putIfAbsent(
            key,
            () => <TypeUsage>{},
          );
          usagesViaSubtypes
              .putIfAbsent(key, () => <TypeUsage>{})
              .addAll(value.difference(knownUsages));
          knownUsages.addAll(value);
        }
        propagatedInputToBaseTypes =
            propagatedInputToBaseTypes ||
            _typeUsageCount(typeUsagesByDeclaration) > usageCountBefore;
      }
    }

    final filteredInterfaceEntries = interfaceDraftsWithAliasEntrypoints.entries
        .where((entry) {
          if (entry.value.entryPoints.isNotEmpty) {
            return true;
          }
          // Keep hidden interfaces only when they are part of a public signature.
          return isPartOfSignature(entry);
        });

    return _AdaptedApiSummary(
      interfaceDeclarations: filteredInterfaceEntries.map((entry) {
        final declaration = entry.value.toInterfaceDeclaration(
          typeUsagesByDeclaration[entry.key] ?? const {},
        );
        return isExperimentalOnly(declaration.entryPoints)
            ? declaration.copyWith(isExperimental: true)
            : declaration;
      }).toList(),
      executableDeclarations: rootExecutables.values
          .where(
            (declaration) => (declaration.entryPoints ?? const {}).isNotEmpty,
          )
          .map(
            (declaration) => isExperimentalOnly(declaration.entryPoints)
                ? declaration.copyWith(isExperimental: true)
                : declaration,
          )
          .toList(),
      fieldDeclarations: rootFields
          .where(
            (declaration) => (declaration.entryPoints ?? const {}).isNotEmpty,
          )
          .map(
            (declaration) => isExperimentalOnly(declaration.entryPoints)
                ? declaration.copyWith(isExperimental: true)
                : declaration,
          )
          .toList(),
      typeAliasDeclarations: rootTypeAliases.values
          .where(
            (declaration) => (declaration.entryPoints ?? const {}).isNotEmpty,
          )
          .map(
            (declaration) => isExperimentalOnly(declaration.entryPoints)
                ? declaration.copyWith(isExperimental: true)
                : declaration,
          )
          .toList(),
      typeHierarchy: typeHierarchy,
    );
  }

  int _typeUsageCount(
    Map<_DeclarationKey, Set<TypeUsage>> typeUsagesByDeclaration,
  ) {
    return typeUsagesByDeclaration.values.fold<int>(
      0,
      (sum, usages) => sum + usages.length,
    );
  }

  void _addInterfaceDraft(
    Map<_DeclarationKey, _InterfaceDraft> drafts,
    _DeclarationKey key,
    _InterfaceDraft draft,
  ) {
    drafts.update(
      key,
      (existing) => existing.mergeWith(draft),
      ifAbsent: () => draft,
    );
  }

  Set<String> _entryPointsForDeclaration(
    api_summary.ApiDeclaration declaration,
    api_summary.ApiLibrary library, {
    required bool hasSinglePublicEntrypoint,
  }) {
    if (declaration.status != api_summary.ApiDeclarationStatus.public) {
      return const <String>{};
    }
    return _entryPointsForLibrary(
      library,
      hasSinglePublicEntrypoint: hasSinglePublicEntrypoint,
    );
  }

  String _declarationLibraryUri(
    api_summary.ApiDeclaration declaration,
    String fallbackLibraryUri,
  ) {
    return _normalizeLibraryUri(declaration.locationUri) ??
        _normalizeLibraryUri(fallbackLibraryUri)!;
  }

  Set<String> _entryPointsForLibrary(
    api_summary.ApiLibrary library, {
    required bool hasSinglePublicEntrypoint,
  }) {
    if (!_isConsideredEntrypointLibrary(library)) {
      return const <String>{};
    }
    final relativePath = _relativePathFromLibraryUri(library.uri);
    return {
      _canonicalEntrypointPath(
        relativePath,
        hasSingleRootEntrypoint: hasSinglePublicEntrypoint,
      ),
    };
  }

  bool _isConsideredEntrypointLibrary(api_summary.ApiLibrary library) {
    if (!library.isPublicEntryPoint) {
      return false;
    }
    if (doConsiderNonSrcAsEntryPoints) {
      return true;
    }
    return !path
            .split(_relativePathFromLibraryUri(library.uri))
            .contains('src') &&
        !path
            .split(_relativePathFromLibraryUri(library.uri))
            .skip(1)
            .isNotEmpty;
  }

  String _canonicalEntrypointPath(
    String relativePath, {
    required bool hasSingleRootEntrypoint,
  }) {
    if (!hasSingleRootEntrypoint || relativePath.contains(path.separator)) {
      return relativePath;
    }
    final fileName = path.basename(relativePath);
    final canonicalFileName = '$packageName.dart';
    if (fileName == canonicalFileName) {
      return relativePath;
    }
    return canonicalFileName;
  }

  ExecutableDeclaration _mergeExecutableDeclaration(
    ExecutableDeclaration existing,
    ExecutableDeclaration incoming,
  ) {
    return existing.copyWith(
      entryPoints: {...?existing.entryPoints, ...?incoming.entryPoints},
    );
  }

  TypeAliasDeclaration _mergeTypeAliasDeclaration(
    TypeAliasDeclaration existing,
    TypeAliasDeclaration incoming,
  ) {
    return existing.copyWith(
      entryPoints: {...?existing.entryPoints, ...?incoming.entryPoints},
    );
  }

  Map<_DeclarationKey, _InterfaceDraft> _flattenInheritedMembers(
    Map<_DeclarationKey, _InterfaceDraft> interfaceDrafts,
  ) {
    final localDeclarationsByName = <String, List<_DeclarationKey>>{};
    for (final key in interfaceDrafts.keys) {
      localDeclarationsByName.putIfAbsent(key.name, () => []).add(key);
    }

    final flattenedDrafts = <_DeclarationKey, _InterfaceDraft>{};
    final activeKeys = <_DeclarationKey>{};

    _InterfaceDraft flattenDraft(_DeclarationKey key) {
      final cached = flattenedDrafts[key];
      if (cached != null) {
        return cached;
      }

      final current = interfaceDrafts[key]!;
      if (current.inheritedTypes.isEmpty || !activeKeys.add(key)) {
        return current;
      }

      var flattened = current;
      for (final inheritedType in current.inheritedTypes) {
        final inheritedKey = _resolveDeclarationKey(
          typeName: _renderType(inheritedType),
          typeFullLibraryName: _libraryUriFromType(inheritedType),
          localDeclarationsByName: localDeclarationsByName,
          interfaceDrafts: interfaceDrafts,
        );
        if (inheritedKey != null) {
          flattened = _inheritMembers(
            flattened,
            flattenDraft(inheritedKey),
            inheritedType,
          );
        }
      }

      activeKeys.remove(key);
      flattenedDrafts[key] = flattened;
      return flattened;
    }

    for (final key in interfaceDrafts.keys) {
      flattenedDrafts[key] = flattenDraft(key);
    }

    return flattenedDrafts;
  }

  _InterfaceDraft _adaptClassLikeDeclaration({
    required api_summary.ApiClass declaration,
    required String relativePath,
    required String libraryUri,
    required Set<String> entryPoints,
    required TypeHierarchy typeHierarchy,
  }) {
    final members = _adaptMembers([
      ...declaration.constructors,
      ...declaration.methods.where(
        (method) => !_isObjectToStringOverride(method),
      ),
    ], relativePath: relativePath);
    final key = _DeclarationKey(name: declaration.name, libraryUri: libraryUri);
    final superTypes = _allSuperTypes(key);

    final usageBaseTypes = <api_summary.ApiType>[
      if (declaration.supertype != null) declaration.supertype!,
      ...declaration.interfaces,
      ...declaration.superclassConstraints,
    ];

    typeHierarchy.registerType(
      TypeIdentifier.fromNameAndLibraryPath(
        typeName: declaration.name,
        libraryPath: libraryUri,
      ),
      superTypes
          .map(_typeIdentifierFromApiType)
          .whereType<TypeIdentifier>()
          .toSet(),
    );

    return _InterfaceDraft(
      name: declaration.name,
      isDeprecated: declaration.isDeprecated,
      isExperimental: declaration.isExperimental,
      isSealed: declaration.modifiers.contains(
        api_summary.ApiClassModifier.isSealed,
      ),
      isAbstract: declaration.modifiers.contains(
        api_summary.ApiClassModifier.isAbstract,
      ),
      typeParameterNames: _typeParameterNames(declaration.typeParameters),
      superTypeNames: superTypes.map(_renderType).toSet(),
      executableDeclarations: members.executables,
      fieldDeclarations: members.fields,
      entryPoints: entryPoints,
      relativePath: relativePath,
      libraryUri: libraryUri,
      sourceExecutables: _sourceExecutables(
        ownerName: declaration.name,
        ownerLibraryUri: libraryUri,
        executables: [...declaration.constructors, ...declaration.methods],
      ),
      baseTypes: usageBaseTypes,
      superClassType: declaration.supertype,
      mixedInTypes: declaration.mixins,
      interfaceTypes: [
        ...declaration.interfaces,
        ...declaration.superclassConstraints,
      ],
    );
  }

  _InterfaceDraft _adaptExtensionDeclaration({
    required api_summary.ApiExtension declaration,
    required String relativePath,
    required String libraryUri,
    required Set<String> entryPoints,
    required TypeHierarchy typeHierarchy,
  }) {
    final members = _adaptMembers(
      declaration.methods,
      relativePath: relativePath,
    );

    typeHierarchy.registerType(
      TypeIdentifier.fromNameAndLibraryPath(
        typeName: declaration.name,
        libraryPath: libraryUri,
      ),
      const {},
    );

    return _InterfaceDraft(
      name: declaration.name,
      isDeprecated: declaration.isDeprecated,
      isExperimental: declaration.isExperimental,
      isSealed: false,
      isAbstract: false,
      typeParameterNames: _typeParameterNames(declaration.typeParameters),
      superTypeNames: const {},
      executableDeclarations: members.executables,
      fieldDeclarations: members.fields,
      entryPoints: entryPoints,
      relativePath: relativePath,
      libraryUri: libraryUri,
      sourceExecutables: _sourceExecutables(
        ownerName: declaration.name,
        ownerLibraryUri: libraryUri,
        executables: declaration.methods,
      ),
      baseTypes: const [],
      extraHierarchyType: declaration.extendedType,
    );
  }

  _InterfaceDraft _adaptExtensionTypeDeclaration({
    required api_summary.ApiExtensionType declaration,
    required String relativePath,
    required String libraryUri,
    required Set<String> entryPoints,
    required TypeHierarchy typeHierarchy,
  }) {
    final members = _adaptMembers([
      ...declaration.constructors,
      ...declaration.methods,
    ], relativePath: relativePath);

    final baseTypes = <api_summary.ApiType>[
      declaration.representationType,
      ...declaration.interfaces,
    ];

    typeHierarchy.registerType(
      TypeIdentifier.fromNameAndLibraryPath(
        typeName: declaration.name,
        libraryPath: libraryUri,
      ),
      baseTypes
          .map(_typeIdentifierFromApiType)
          .whereType<TypeIdentifier>()
          .toSet(),
    );

    return _InterfaceDraft(
      name: declaration.name,
      isDeprecated: declaration.isDeprecated,
      isExperimental: declaration.isExperimental,
      isSealed: false,
      isAbstract: false,
      typeParameterNames: _typeParameterNames(declaration.typeParameters),
      superTypeNames: baseTypes.map(_renderType).toSet(),
      executableDeclarations: members.executables,
      fieldDeclarations: members.fields,
      entryPoints: entryPoints,
      relativePath: relativePath,
      libraryUri: libraryUri,
      sourceExecutables: _sourceExecutables(
        ownerName: declaration.name,
        ownerLibraryUri: libraryUri,
        executables: [...declaration.constructors, ...declaration.methods],
      ),
      baseTypes: baseTypes,
      interfaceTypes: declaration.interfaces,
    );
  }

  /// Adapts the [executables] of a type, joining getters and setters into
  /// fields.
  ///
  /// Members have no entry points of their own. They are reachable through
  /// their type, whose entry points are compared already.
  ({List<ExecutableDeclaration> executables, List<FieldDeclaration> fields})
  _adaptMembers(
    Iterable<api_summary.ApiExecutable> executables, {
    required String relativePath,
  }) {
    const entryPoints = <String>{};
    final executableDeclarations = <ExecutableDeclaration>[];
    final fieldAccumulators = <String, _FieldAccumulator>{};
    for (final executable in executables) {
      if (_isFieldLikeExecutable(executable.kind)) {
        final fieldName = _fieldNameForExecutable(executable.name);
        fieldAccumulators
            .putIfAbsent(
              fieldName,
              () => _FieldAccumulator(
                name: fieldName,
                relativePath: relativePath,
                entryPoints: entryPoints,
              ),
            )
            .addExecutable(executable);
      } else {
        executableDeclarations.add(
          _adaptExecutableDeclaration(
            declaration: executable,
            relativePath: relativePath,
            entryPoints: entryPoints,
          ),
        );
      }
    }
    return (
      executables: executableDeclarations,
      fields: [for (final field in fieldAccumulators.values) field.build()],
    );
  }

  /// Adds the members [draft] inherits from [superDraft], which it extends,
  /// mixes in or implements as [superType].
  _InterfaceDraft _inheritMembers(
    _InterfaceDraft draft,
    _InterfaceDraft superDraft,
    api_summary.ApiType superType,
  ) {
    String keyOf(_SourceExecutableData executable) =>
        '${executable.declaration.kind.name}:${executable.declaration.name}';
    final ownKeys = draft.sourceExecutables.map(keyOf).toSet();
    final typeArguments = _typeArgumentsOf(
      superType,
      superDraft.typeParameterNames,
    );
    final inheritedSourceExecutables = [
      for (final executable in superDraft.sourceExecutables)
        // Constructors and static members are not inherited.
        if (executable.declaration.kind !=
                api_summary.ApiExecutableKind.constructor &&
            !executable.declaration.isStatic &&
            !ownKeys.contains(keyOf(executable)))
          executable.inheritedWith(typeArguments),
    ];
    if (inheritedSourceExecutables.isEmpty) {
      return draft;
    }

    final inheritedMembers = _adaptMembers(
      inheritedSourceExecutables
          .map((executable) => executable.memberDeclaration)
          .where((executable) => !_isObjectToStringOverride(executable)),
      relativePath: draft.relativePath,
    );
    final executableNames = draft.executableDeclarations
        .map((declaration) => declaration.name)
        .toSet();
    final fieldNames = draft.fieldDeclarations
        .map((declaration) => declaration.name)
        .toSet();
    return draft.withInheritedMembers(
      executableDeclarations: inheritedMembers.executables
          .where((declaration) => !executableNames.contains(declaration.name))
          .toList(),
      fieldDeclarations: inheritedMembers.fields
          .where((declaration) => !fieldNames.contains(declaration.name))
          .toList(),
      sourceExecutables: inheritedSourceExecutables,
    );
  }

  /// The types [declaration] directly extends, implements or mixes in.
  List<api_summary.ApiType> _directSuperTypes(
    api_summary.ApiClass declaration, {
    required bool isEnum,
  }) {
    return [
      if (declaration.supertype != null) declaration.supertype!,
      // api_summary gives enums no supertype; every enum is an `Enum`.
      if (isEnum) _coreType('Enum'),
      ...declaration.interfaces,
      ...declaration.mixins,
      ...declaration.superclassConstraints,
    ];
  }

  /// All super types of the class-like declaration [key], like the analyzer's
  /// `allSupertypes`, with the type arguments of [key] applied.
  List<api_summary.ApiType> _allSuperTypes(_DeclarationKey key) {
    final cached = _allSuperTypesByKey[key];
    if (cached != null) {
      return cached;
    }
    // Guards against cycles in invalid code.
    _allSuperTypesByKey[key] = const [];
    final declaration = _classLikeDeclarations[key];
    if (declaration == null) {
      return const [];
    }
    final superTypes = <String, api_summary.ApiType>{};
    void add(api_summary.ApiType type) =>
        superTypes.putIfAbsent(_renderType(type), () => type);
    for (final superType in _directSuperTypes(
      declaration.declaration,
      isEnum: declaration.isEnum,
    )) {
      add(superType);
      if (superType case api_summary.ApiInterfaceType(
        :final name,
        :final libraryUri,
      )) {
        final superLibraryUri = _normalizeLibraryUri(libraryUri);
        if (superLibraryUri == null) {
          continue;
        }
        final superKey = _DeclarationKey(
          name: name,
          libraryUri: superLibraryUri,
        );
        final superDeclaration = _classLikeDeclarations[superKey];
        if (superDeclaration == null) {
          continue;
        }
        final typeArguments = _typeArgumentsOf(
          superType,
          superDeclaration.declaration.typeParameters.keys,
        );
        for (final inheritedSuperType in _allSuperTypes(superKey)) {
          add(_substituteType(inheritedSuperType, typeArguments));
        }
      }
    }
    if (key != const _DeclarationKey(name: 'Object', libraryUri: 'dart:core')) {
      add(_coreType('Object'));
    }
    return _allSuperTypesByKey[key] = superTypes.values.toList();
  }

  ExecutableDeclaration _adaptExecutableDeclaration({
    required api_summary.ApiExecutable declaration,
    required String relativePath,
    required Set<String> entryPoints,
  }) {
    return ExecutableDeclaration(
      returnTypeName: _renderType(declaration.returnType),
      returnTypeFullLibraryName: _libraryUriFromType(declaration.returnType),
      name: _adaptExecutableName(declaration),
      isDeprecated: declaration.isDeprecated,
      isExperimental: declaration.isExperimental,
      parameters: declaration.parameters
          .map(
            (parameter) => ExecutableParameterDeclaration(
              isRequired: parameter.isRequired,
              isNamed: parameter.isNamed,
              name: parameter.name,
              isDeprecated: parameter.isDeprecated,
              isExperimental: false,
              typeName: _renderType(parameter.type),
              typeFullLibraryName: _libraryUriFromType(parameter.type),
              relativePath: relativePath,
            ),
          )
          .toList(),
      typeParameterNames: _typeParameterNames(declaration.typeParameters),
      type: declaration.kind == api_summary.ApiExecutableKind.constructor
          ? ExecutableType.constructor
          : ExecutableType.method,
      isStatic: declaration.isStatic,
      entryPoints: entryPoints,
      relativePath: relativePath,
    );
  }

  bool _isObjectToStringOverride(api_summary.ApiExecutable declaration) {
    return declaration.kind == api_summary.ApiExecutableKind.method &&
        declaration.name == 'toString' &&
        declaration.parameters.isEmpty &&
        _renderType(declaration.returnType) == 'String';
  }

  String _adaptExecutableName(api_summary.ApiExecutable declaration) {
    if (declaration.kind != api_summary.ApiExecutableKind.method ||
        !_dartOperatorNames.contains(declaration.name)) {
      return declaration.name;
    }
    final prefix = declaration.parameters.isEmpty ? 'unary' : 'binary';
    if (declaration.name.startsWith(prefix)) {
      return declaration.name;
    }
    return '$prefix${declaration.name}';
  }

  void _recordExecutableTypeUsages({
    required api_summary.ApiExecutable declaration,
    required Map<String, List<_DeclarationKey>> localDeclarationsByName,
    required Map<_DeclarationKey, _InterfaceDraft> interfaceDrafts,
    required Map<_DeclarationKey, Set<TypeUsage>> typeUsagesByDeclaration,
    required String referringElementName,
    required bool isVisibleForTesting,
    required String referringLibraryUri,
  }) {
    if (declaration.kind != api_summary.ApiExecutableKind.constructor) {
      _recordTypeUsage(
        apiType: declaration.returnType,
        localDeclarationsByName: localDeclarationsByName,
        interfaceDrafts: interfaceDrafts,
        typeUsagesByDeclaration: typeUsagesByDeclaration,
        kind: TypeUsageKind.output,
        referringElementName: referringElementName,
        isVisibleForTesting: isVisibleForTesting,
        referringLibraryUri: referringLibraryUri,
      );
    }
    // Getters and setters are reported as the field they represent.
    final isField = _isFieldLikeExecutable(declaration.kind);
    for (final parameter in declaration.parameters) {
      _recordTypeUsage(
        apiType: parameter.type,
        localDeclarationsByName: localDeclarationsByName,
        interfaceDrafts: interfaceDrafts,
        typeUsagesByDeclaration: typeUsagesByDeclaration,
        kind: TypeUsageKind.input,
        referringElementName: isField || parameter.name.isEmpty
            ? referringElementName
            : '$referringElementName::${parameter.name}',
        isVisibleForTesting: isVisibleForTesting,
        referringLibraryUri: referringLibraryUri,
      );
    }
    for (final typeParameter in declaration.typeParameters.entries) {
      final typeParameterBound = typeParameter.value;
      if (typeParameterBound == null) {
        continue;
      }
      _recordTypeUsage(
        apiType: typeParameterBound,
        localDeclarationsByName: localDeclarationsByName,
        interfaceDrafts: interfaceDrafts,
        typeUsagesByDeclaration: typeUsagesByDeclaration,
        kind: TypeUsageKind.hierarchy,
        referringElementName: '$referringElementName::${typeParameter.key}',
        isVisibleForTesting: isVisibleForTesting,
        referringLibraryUri: referringLibraryUri,
      );
    }
  }

  void _recordExecutableTypeUsagesFromExecutableModel({
    required ExecutableDeclaration declaration,
    required Map<String, List<_DeclarationKey>> localDeclarationsByName,
    required Map<_DeclarationKey, _InterfaceDraft> interfaceDrafts,
    required Map<_DeclarationKey, Set<TypeUsage>> typeUsagesByDeclaration,
    required String referringLibraryUri,
  }) {
    final referringElementName = _qualifiedElementName(referringLibraryUri, [
      declaration.name,
    ]);
    _recordTypeUsageByName(
      typeName: declaration.returnTypeName,
      typeFullLibraryName: declaration.returnTypeFullLibraryName,
      localDeclarationsByName: localDeclarationsByName,
      interfaceDrafts: interfaceDrafts,
      typeUsagesByDeclaration: typeUsagesByDeclaration,
      kind: TypeUsageKind.output,
      referringElementName: referringElementName,
      referringLibraryUri: referringLibraryUri,
    );
    for (final parameter in declaration.parameters) {
      _recordTypeUsageByName(
        typeName: parameter.typeName,
        typeFullLibraryName: parameter.typeFullLibraryName,
        localDeclarationsByName: localDeclarationsByName,
        interfaceDrafts: interfaceDrafts,
        typeUsagesByDeclaration: typeUsagesByDeclaration,
        kind: TypeUsageKind.input,
        referringElementName: parameter.name.isEmpty
            ? referringElementName
            : '$referringElementName::${parameter.name}',
        referringLibraryUri: referringLibraryUri,
      );
    }
  }

  void _recordTypeUsage({
    required api_summary.ApiType apiType,
    required Map<String, List<_DeclarationKey>> localDeclarationsByName,
    required Map<_DeclarationKey, _InterfaceDraft> interfaceDrafts,
    required Map<_DeclarationKey, Set<TypeUsage>> typeUsagesByDeclaration,
    required TypeUsageKind kind,
    required String referringElementName,
    bool isVisibleForTesting = false,
    String? referringLibraryUri,
    Set<_DeclarationKey> visitedTypeAliases = const {},
  }) {
    final libraryUri = _libraryUriFromType(apiType);
    final typeName = _renderType(apiType);
    _recordTypeUsageByName(
      typeName: typeName,
      typeFullLibraryName: libraryUri,
      localDeclarationsByName: localDeclarationsByName,
      interfaceDrafts: interfaceDrafts,
      typeUsagesByDeclaration: typeUsagesByDeclaration,
      kind: kind,
      referringElementName: referringElementName,
      isVisibleForTesting: isVisibleForTesting,
      referringLibraryUri: referringLibraryUri,
    );

    final typeAliasKey = _resolveTypeAliasKey(
      typeName: typeName,
      typeFullLibraryName: libraryUri,
    );
    if (typeAliasKey != null && !visitedTypeAliases.contains(typeAliasKey)) {
      final aliasedType = _typeAliasTargets[typeAliasKey];
      if (aliasedType != null) {
        _recordTypeUsage(
          apiType: aliasedType,
          localDeclarationsByName: localDeclarationsByName,
          interfaceDrafts: interfaceDrafts,
          typeUsagesByDeclaration: typeUsagesByDeclaration,
          kind: kind,
          referringElementName: referringElementName,
          isVisibleForTesting: isVisibleForTesting,
          referringLibraryUri: referringLibraryUri,
          visitedTypeAliases: {...visitedTypeAliases, typeAliasKey},
        );
      }
    }

    switch (apiType) {
      case api_summary.ApiInterfaceType(:final typeArguments):
        for (final typeArgument in typeArguments) {
          _recordTypeUsage(
            apiType: typeArgument,
            localDeclarationsByName: localDeclarationsByName,
            interfaceDrafts: interfaceDrafts,
            typeUsagesByDeclaration: typeUsagesByDeclaration,
            kind: kind,
            referringElementName: referringElementName,
            isVisibleForTesting: isVisibleForTesting,
            referringLibraryUri: referringLibraryUri,
          );
        }
      case api_summary.ApiFunctionType(
        :final returnType,
        :final typeParameters,
        :final parameters,
      ):
        _recordTypeUsage(
          apiType: returnType,
          localDeclarationsByName: localDeclarationsByName,
          interfaceDrafts: interfaceDrafts,
          typeUsagesByDeclaration: typeUsagesByDeclaration,
          kind: kind,
          referringElementName: referringElementName,
          isVisibleForTesting: isVisibleForTesting,
          referringLibraryUri: referringLibraryUri,
        );
        // A callback that is passed in receives its arguments from the
        // package, a returned function receives them from the caller.
        final parameterKind = switch (kind) {
          TypeUsageKind.input => TypeUsageKind.output,
          TypeUsageKind.output => TypeUsageKind.input,
          _ => kind,
        };
        for (final parameter in parameters) {
          _recordTypeUsage(
            apiType: parameter.type,
            localDeclarationsByName: localDeclarationsByName,
            interfaceDrafts: interfaceDrafts,
            typeUsagesByDeclaration: typeUsagesByDeclaration,
            kind: parameterKind,
            referringElementName: referringElementName,
            isVisibleForTesting: isVisibleForTesting,
            referringLibraryUri: referringLibraryUri,
          );
        }
        for (final bound
            in typeParameters.values.whereType<api_summary.ApiType>()) {
          _recordTypeUsage(
            apiType: bound,
            localDeclarationsByName: localDeclarationsByName,
            interfaceDrafts: interfaceDrafts,
            typeUsagesByDeclaration: typeUsagesByDeclaration,
            kind: TypeUsageKind.hierarchy,
            referringElementName: referringElementName,
            isVisibleForTesting: isVisibleForTesting,
            referringLibraryUri: referringLibraryUri,
          );
        }
      case api_summary.ApiRecordType(
        :final positionalFields,
        :final namedFields,
      ):
        for (final field in positionalFields) {
          _recordTypeUsage(
            apiType: field,
            localDeclarationsByName: localDeclarationsByName,
            interfaceDrafts: interfaceDrafts,
            typeUsagesByDeclaration: typeUsagesByDeclaration,
            kind: kind,
            referringElementName: referringElementName,
            isVisibleForTesting: isVisibleForTesting,
            referringLibraryUri: referringLibraryUri,
          );
        }
        for (final field in namedFields) {
          _recordTypeUsage(
            apiType: field.type,
            localDeclarationsByName: localDeclarationsByName,
            interfaceDrafts: interfaceDrafts,
            typeUsagesByDeclaration: typeUsagesByDeclaration,
            kind: kind,
            referringElementName: referringElementName,
            isVisibleForTesting: isVisibleForTesting,
            referringLibraryUri: referringLibraryUri,
          );
        }
      default:
        break;
    }
  }

  void _recordTypeUsageByName({
    required String typeName,
    required String? typeFullLibraryName,
    required Map<String, List<_DeclarationKey>> localDeclarationsByName,
    required Map<_DeclarationKey, _InterfaceDraft> interfaceDrafts,
    required Map<_DeclarationKey, Set<TypeUsage>> typeUsagesByDeclaration,
    required TypeUsageKind kind,
    required String referringElementName,
    bool isVisibleForTesting = false,
    String? referringLibraryUri,
  }) {
    final declarationKey = _resolveDeclarationKey(
      typeName: typeName,
      typeFullLibraryName: typeFullLibraryName,
      localDeclarationsByName: localDeclarationsByName,
      interfaceDrafts: interfaceDrafts,
    );
    if (declarationKey == null) {
      return;
    }
    typeUsagesByDeclaration
        .putIfAbsent(declarationKey, () => <TypeUsage>{})
        .add(
          TypeUsage(
            kind: kind,
            referringElementName: referringElementName,
            isVisibleForTesting: isVisibleForTesting,
          ),
        );
  }

  _DeclarationKey? _resolveDeclarationKey({
    required String typeName,
    required String? typeFullLibraryName,
    required Map<String, List<_DeclarationKey>> localDeclarationsByName,
    required Map<_DeclarationKey, _InterfaceDraft> interfaceDrafts,
  }) {
    if (typeName.isEmpty) {
      return null;
    }
    final bareTypeName = _stripTypeSuffixes(typeName);
    final normalizedLibraryUri = _normalizeLibraryUri(typeFullLibraryName);
    if (normalizedLibraryUri != null) {
      final candidate = _DeclarationKey(
        name: bareTypeName,
        libraryUri: normalizedLibraryUri,
      );
      if (interfaceDrafts.containsKey(candidate)) {
        return candidate;
      }
    }
    final candidates = localDeclarationsByName[bareTypeName];
    if (candidates == null || candidates.length != 1) {
      return null;
    }
    return candidates.single;
  }

  _DeclarationKey? _resolveTypeAliasKey({
    required String typeName,
    required String? typeFullLibraryName,
  }) {
    if (typeName.isEmpty) {
      return null;
    }
    final bareTypeName = _stripTypeSuffixes(typeName);
    final normalizedLibraryUri = _normalizeLibraryUri(typeFullLibraryName);
    if (normalizedLibraryUri != null) {
      final candidate = _DeclarationKey(
        name: bareTypeName,
        libraryUri: normalizedLibraryUri,
      );
      if (_typeAliasTargets.containsKey(candidate)) {
        return candidate;
      }
    }
    final candidates = _localTypeAliasesByName[bareTypeName];
    if (candidates == null || candidates.length != 1) {
      return null;
    }
    return candidates.single;
  }

  bool _isFieldLikeExecutable(api_summary.ApiExecutableKind kind) {
    return kind == api_summary.ApiExecutableKind.getter ||
        kind == api_summary.ApiExecutableKind.setter;
  }

  String _fieldNameForExecutable(String name) {
    return name.endsWith('=') ? name.substring(0, name.length - 1) : name;
  }

  api_summary.ApiInterfaceType _coreType(String name) {
    return api_summary.ApiInterfaceType(
      name: name,
      libraryUri: 'dart:core',
      typeArguments: const [],
      isNullable: false,
    );
  }

  List<_SourceExecutableData> _sourceExecutables({
    required String ownerName,
    required String ownerLibraryUri,
    required Iterable<api_summary.ApiExecutable> executables,
  }) {
    return [
      for (final executable in executables)
        _SourceExecutableData(
          declaration: executable,
          ownerName: ownerName,
          ownerLibraryUri: ownerLibraryUri,
        ),
    ];
  }

  String _packageLibraryUri(String relativePath) {
    return 'package:$packageName/$relativePath';
  }

  /// Returns the name a type usage is reported with: the library the
  /// referring element is declared in, followed by the [names] leading to it
  /// (e.g. `my_library.dart::MyClass::myMethod`).
  String _qualifiedElementName(String libraryUri, List<String> names) {
    final uri = Uri.tryParse(libraryUri);
    var libraryName = libraryUri;
    if (uri != null) {
      // Only the part of the library path below `lib` (file URIs) or `src`
      // (package URIs) is relevant for locating the element.
      final segments = [...uri.pathSegments];
      final rootIndex = segments.lastIndexOf(
        uri.isScheme('file') ? 'lib' : 'src',
      );
      if (rootIndex >= 0) {
        segments.removeRange(0, rootIndex + 1);
      }
      libraryName = segments.join('/');
    }
    return [libraryName, ...names].where((part) => part.isNotEmpty).join('::');
  }

  String _relativePathFromLibraryUri(String libraryUri) {
    final normalizedUri = _normalizeLibraryUri(libraryUri);
    if (normalizedUri == null) {
      return libraryUri;
    }
    if (normalizedUri.startsWith('package:$packageName/')) {
      return normalizedUri.substring('package:$packageName/'.length);
    }
    final uri = Uri.tryParse(normalizedUri);
    if (uri != null && uri.scheme == 'file') {
      final libPath = path.join(packagePath, 'lib');
      final filePath = path.normalize(uri.toFilePath());
      if (path.isWithin(libPath, filePath) || filePath == libPath) {
        return path.relative(filePath, from: libPath);
      }
    }
    return normalizedUri;
  }

  List<String> _typeParameterNames(
    Map<String, api_summary.ApiType?> typeParameters,
  ) {
    return typeParameters.keys.toList();
  }

  TypeIdentifier? _typeIdentifierFromApiType(api_summary.ApiType type) {
    final libraryUri = _libraryUriFromType(type);
    final typeName = _renderType(type);
    if (typeName.isEmpty) {
      return null;
    }
    return TypeIdentifier.fromNameAndLibraryPath(
      typeName: typeName,
      libraryPath: libraryUri,
    );
  }
}
