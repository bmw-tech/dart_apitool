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
      for (final (declaration, kind) in [
        for (final declaration in library.classes)
          (declaration, InterfaceKind.classDeclaration),
        for (final declaration in library.enums)
          (declaration, InterfaceKind.enumDeclaration),
        for (final declaration in library.mixins)
          (declaration, InterfaceKind.mixinDeclaration),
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
          kind: kind,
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
          aliasedTypeFullLibraryName: _libraryUriFromType(
            declaration.aliasedType,
          ),
          isFunctionTypeAlias:
              declaration.aliasedType is api_summary.ApiFunctionType,
          typeParameterNames: _typeParameterNames(declaration.typeParameters),
          typeParameterBounds: _typeParameterBounds(declaration.typeParameters),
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
    void recordDraftTypeUsages(_DeclarationKey key, _InterfaceDraft draft) {
      if (!draftsWithRecordedUsages.add(key)) {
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
        _recordExecutableTypeUsages(
          declaration: executable.memberDeclaration,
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

    // An interface is part of a signature if it isn't only used as a base
    // type.
    bool isPartOfSignature(MapEntry<_DeclarationKey, _InterfaceDraft> entry) {
      final usages = typeUsagesByDeclaration[entry.key] ?? const <TypeUsage>{};
      return usages.any((usage) => usage.kind != TypeUsageKind.hierarchy);
    }

    // A hidden interface that is part of a public signature exposes the types
    // of its own members as well.
    var recordedHiddenInterface = true;
    while (recordedHiddenInterface) {
      recordedHiddenInterface = false;
      for (final entry in interfaceDraftsWithAliasEntrypoints.entries) {
        if (!draftsWithRecordedUsages.contains(entry.key) &&
            isPartOfSignature(entry)) {
          recordDraftTypeUsages(entry.key, entry.value);
          recordedHiddenInterface = true;
        }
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

      final inheritedMembers = <_SourceExecutableData>[];
      for (final inheritedType in current.inheritedTypes) {
        final inheritedKey = _resolveDeclarationKey(
          typeName: _renderType(inheritedType),
          typeFullLibraryName: _libraryUriFromType(inheritedType),
          localDeclarationsByName: localDeclarationsByName,
          interfaceDrafts: interfaceDrafts,
        );
        if (inheritedKey != null) {
          final inherited = flattenDraft(inheritedKey);
          final arguments = _typeArgumentsOf(
            inheritedType,
            inherited.typeParameterNames,
          );
          inheritedMembers.addAll(
            inherited.sourceExecutables.map(
              (member) => member.inheritedWith(arguments),
            ),
          );
        }
      }

      final flattened = _inheritMembers(current, inheritedMembers);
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
    required InterfaceKind kind,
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

    final modifiers = declaration.modifiers;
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
      traits: _InterfaceTraits(
        kind: kind,
        isBase: modifiers.contains(api_summary.ApiClassModifier.isBase),
        isInterface: modifiers.contains(
          api_summary.ApiClassModifier.isInterface,
        ),
        isFinal: modifiers.contains(api_summary.ApiClassModifier.isFinal),
        isMixinClass:
            kind == InterfaceKind.classDeclaration &&
            modifiers.contains(api_summary.ApiClassModifier.isMixin),
        sealedSubtypeNames: declaration.immediateSubtypes.toSet(),
        hasNonPublicSealedSubtypes: declaration.hasNonPublicSubtypes,
        superclassConstraintNames: declaration.superclassConstraints
            .map(_renderType)
            .toSet(),
        typeParameterBounds: _typeParameterBounds(declaration.typeParameters),
      ),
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
      traits: _InterfaceTraits(
        kind: InterfaceKind.extension,
        extendedTypeName: _renderType(declaration.extendedType),
        extendedTypeFullLibraryName: _libraryUriFromType(
          declaration.extendedType,
        ),
        typeParameterBounds: _typeParameterBounds(declaration.typeParameters),
      ),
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
      traits: _InterfaceTraits(
        kind: InterfaceKind.extensionType,
        typeParameterBounds: _typeParameterBounds(declaration.typeParameters),
      ),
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

  /// Selects the combined inherited signatures, preserving explicit members
  /// and joining accessors that come from different base types.
  _InterfaceDraft _inheritMembers(
    _InterfaceDraft draft,
    List<_SourceExecutableData> candidates,
  ) {
    String keyOf(_SourceExecutableData executable) =>
        '${executable.declaration.kind.name}:${_adaptExecutableName(executable.declaration)}';
    final ownKeys = draft.sourceExecutables.map(keyOf).toSet();
    final inherited = <String, List<_SourceExecutableData>>{};
    for (final candidate in candidates) {
      if (candidate.declaration.kind ==
              api_summary.ApiExecutableKind.constructor ||
          candidate.declaration.isStatic ||
          ownKeys.contains(keyOf(candidate))) {
        continue;
      }
      inherited.putIfAbsent(keyOf(candidate), () => []).add(candidate);
    }
    // Dart's combined interface uses a signature that is a subtype of every
    // inherited signature. Choosing by declaration order loses narrower returns
    // and wider parameters, including after generic substitution.
    final ownTypeParameters =
        _classLikeDeclarations[_DeclarationKey(
              name: draft.name,
              libraryUri: draft.libraryUri,
            )]
            ?.declaration
            .typeParameters ??
        const {};
    final bounds = <String, api_summary.ApiType>{
      for (final MapEntry(:key, :value) in ownTypeParameters.entries)
        if (value != null) key: value,
    };
    final selected = <_SourceExecutableData>[];
    for (final MapEntry(key: memberKey, value: members) in inherited.entries) {
      final combined = members
          .where(
            (candidate) => members.every(
              (other) => _isFunctionSubtype(
                _functionType(candidate.memberDeclaration),
                _functionType(other.memberDeclaration),
                bounds,
              ),
            ),
          )
          .firstOrNull;
      if (combined == null) {
        // Valid Dart always has a combined member signature, so getting here
        // means the summary based subtype check is missing a rule. Keep the
        // first declaration, but make the gap visible.
        logWarning(
          'No combined member signature found for '
          '${draft.name}.$memberKey; using the first inherited declaration.',
          extras: {
            'candidates': members
                .map((m) => _renderType(_functionType(m.memberDeclaration)))
                .join(' | '),
          },
        );
      }
      selected.add(combined ?? members.first);
    }
    final members = _adaptMembers(
      [...draft.sourceExecutables, ...selected]
          .map((executable) => executable.memberDeclaration)
          .where((executable) => !_isObjectToStringOverride(executable)),
      relativePath: draft.relativePath,
    );
    return draft.withInheritedMembers(
      executableDeclarations: members.executables,
      fieldDeclarations: members.fields,
      sourceExecutables: selected,
    );
  }

  api_summary.ApiFunctionType _functionType(api_summary.ApiExecutable member) =>
      api_summary.ApiFunctionType(
        returnType: member.returnType,
        parameters: member.parameters,
        typeParameters: member.typeParameters,
        isNullable: false,
      );

  /// Whether [sub] is a subtype of [sup]. [bounds] are the bounds of the type
  /// parameters in scope.
  bool _isFunctionSubtype(
    api_summary.ApiFunctionType sub,
    api_summary.ApiFunctionType sup, [
    Map<String, api_summary.ApiType> bounds = const {},
  ]) {
    if (sub.typeParameters.length != sup.typeParameters.length) return false;
    // Generic methods may name their bound variables differently.
    final occupiedNames = {
      ..._typeParameterNamesIn(sub),
      ..._typeParameterNamesIn(sup),
    };
    final canonicalNames = <String>[];
    var index = 0;
    while (canonicalNames.length < sub.typeParameters.length) {
      final name = '#${index++}';
      if (!occupiedNames.contains(name)) canonicalNames.add(name);
    }
    Map<String, api_summary.ApiType> variables(
      api_summary.ApiFunctionType type,
    ) => {
      for (final (index, name) in type.typeParameters.keys.indexed)
        name: api_summary.ApiTypeParameterType(
          name: canonicalNames[index],
          isNullable: false,
        ),
    };
    final subVariables = variables(sub);
    final supVariables = variables(sup);
    final subBounds = sub.typeParameters.values.toList();
    final supBounds = sup.typeParameters.values.toList();
    final scope = {...bounds};
    for (var i = 0; i < subBounds.length; i++) {
      final subBound = _substituteType(
        subBounds[i] ?? _asNullable(_coreType('Object')),
        subVariables,
      );
      final supBound = _substituteType(
        supBounds[i] ?? _asNullable(_coreType('Object')),
        supVariables,
      );
      if (!_isSummarySubtype(subBound, supBound, scope) ||
          !_isSummarySubtype(supBound, subBound, scope)) {
        return false;
      }
      scope[canonicalNames[i]] = subBound;
    }
    if (!_isSummarySubtype(
      _substituteType(sub.returnType, subVariables),
      _substituteType(sup.returnType, supVariables),
      scope,
    )) {
      return false;
    }
    final subPositional = sub.parameters.where((p) => !p.isNamed).toList();
    final supPositional = sup.parameters.where((p) => !p.isNamed).toList();
    if (subPositional.length < supPositional.length ||
        subPositional.where((p) => !p.isOptionalPositional).length >
            supPositional.where((p) => !p.isOptionalPositional).length) {
      return false;
    }
    bool accepts(api_summary.ApiParameter sub, api_summary.ApiParameter sup) =>
        _isSummarySubtype(
          _substituteType(sup.type, supVariables),
          _substituteType(sub.type, subVariables),
          scope,
        );
    for (var i = 0; i < supPositional.length; i++) {
      if (!accepts(subPositional[i], supPositional[i])) return false;
    }
    final subNamed = {
      for (final p in sub.parameters.where((p) => p.isNamed)) p.name: p,
    };
    final supNamed = {
      for (final p in sup.parameters.where((p) => p.isNamed)) p.name: p,
    };
    for (final parameter in subNamed.values.where((p) => p.isRequired)) {
      if (!(supNamed[parameter.name]?.isRequired ?? false)) return false;
    }
    for (final parameter in supNamed.values) {
      final accepted = subNamed[parameter.name];
      if (accepted == null || !accepts(accepted, parameter)) return false;
    }
    return true;
  }

  /// Subtyping of summarized signatures, without resolving the package again.
  ///
  /// [bounds] are the bounds of the type parameters in scope; type parameters
  /// without one are bound by `Object?`.
  bool _isSummarySubtype(
    api_summary.ApiType sub,
    api_summary.ApiType sup, [
    Map<String, api_summary.ApiType> bounds = const {},
  ]) {
    bool isSubtype(api_summary.ApiType sub, api_summary.ApiType sup) =>
        _isSummarySubtype(sub, sup, bounds);
    bool acceptsNull(api_summary.ApiType type) => switch (type) {
      api_summary.ApiDynamicType() || api_summary.ApiVoidType() => true,
      api_summary.ApiInterfaceType(name: 'Null', libraryUri: 'dart:core') =>
        true,
      // `FutureOr<T?>` contains `null` even without its own `?`.
      api_summary.ApiInterfaceType(
        name: 'FutureOr',
        libraryUri: 'dart:async',
        :final isNullable,
        :final typeArguments,
      ) =>
        isNullable ||
            typeArguments.length != 1 ||
            acceptsNull(typeArguments.single),
      api_summary.ApiInterfaceType(:final isNullable) ||
      api_summary.ApiTypeParameterType(:final isNullable) ||
      api_summary.ApiFunctionType(:final isNullable) ||
      api_summary.ApiRecordType(:final isNullable) => isNullable,
    };
    // Whether [type] may evaluate to `null` (so it is not a subtype of
    // non-nullable `Object`). Type parameters without an explicit bound are
    // bound by `Object?` and are therefore potentially nullable.
    bool potentiallyNullable(
      api_summary.ApiType type, [
      Set<String> visited = const {},
    ]) => switch (type) {
      api_summary.ApiTypeParameterType(:final name, :final isNullable) =>
        isNullable ||
            (!visited.contains(name) &&
                (bounds[name] == null ||
                    potentiallyNullable(bounds[name]!, {...visited, name}))),
      api_summary.ApiInterfaceType(
        name: 'FutureOr',
        libraryUri: 'dart:async',
        :final isNullable,
        :final typeArguments,
      ) =>
        isNullable ||
            typeArguments.length != 1 ||
            potentiallyNullable(typeArguments.single, visited),
      _ => acceptsNull(type),
    };
    if (sup is api_summary.ApiDynamicType || sup is api_summary.ApiVoidType) {
      return true;
    }
    if (sup is api_summary.ApiInterfaceType &&
        sup.libraryUri == 'dart:core' &&
        sup.name == 'Object' &&
        (sup.isNullable || !potentiallyNullable(sub))) {
      return true;
    }
    if (sub is api_summary.ApiInterfaceType && sub.libraryUri == 'dart:core') {
      if (sub.name == 'Never') return !sub.isNullable || acceptsNull(sup);
      if (sub.name == 'Null') return acceptsNull(sup);
    }
    // `FutureOr<S>` is the union of `Future<S>` and `S`.
    if (_futureOrArgument(sub) case final argument?) {
      final isNullable = (sub as api_summary.ApiInterfaceType).isNullable;
      return isSubtype(_future(argument, isNullable: isNullable), sup) &&
          isSubtype(isNullable ? _asNullable(argument) : argument, sup);
    }
    if (_futureOrArgument(sup) case final argument?) {
      final isNullable = (sup as api_summary.ApiInterfaceType).isNullable;
      return isSubtype(sub, _future(argument, isNullable: isNullable)) ||
          isSubtype(sub, isNullable ? _asNullable(argument) : argument);
    }
    if (sub is api_summary.ApiTypeParameterType &&
        sup is api_summary.ApiTypeParameterType &&
        sub.name == sup.name) {
      return !sub.isNullable || sup.isNullable;
    }
    if (potentiallyNullable(sub) && !acceptsNull(sup)) return false;
    if (sub is api_summary.ApiTypeParameterType) {
      // A type parameter is a subtype of everything its bound is. Unbounded
      // type parameters default to `Object?`, whose supertypes (`Object?`,
      // `dynamic`, `void`, `FutureOr<Object?>`) are already handled above.
      final bound = bounds[sub.name];
      if (bound == null) return false;
      return isSubtype(sub.isNullable ? _asNullable(bound) : bound, sup);
    }
    if (sup is api_summary.ApiInterfaceType &&
        sup.libraryUri == 'dart:core' &&
        ((sup.name == 'Function' && sub is api_summary.ApiFunctionType) ||
            (sup.name == 'Record' && sub is api_summary.ApiRecordType))) {
      return true;
    }
    if (sub is api_summary.ApiFunctionType &&
        sup is api_summary.ApiFunctionType) {
      return _isFunctionSubtype(sub, sup, bounds);
    }
    if (sub is api_summary.ApiRecordType && sup is api_summary.ApiRecordType) {
      if (sub.positionalFields.length != sup.positionalFields.length ||
          sub.namedFields.length != sup.namedFields.length) {
        return false;
      }
      for (var i = 0; i < sub.positionalFields.length; i++) {
        if (!isSubtype(sub.positionalFields[i], sup.positionalFields[i])) {
          return false;
        }
      }
      final fields = {
        for (final field in sub.namedFields) field.name: field.type,
      };
      return sup.namedFields.every(
        (field) =>
            fields.containsKey(field.name) &&
            isSubtype(fields[field.name]!, field.type),
      );
    }
    if (sub is! api_summary.ApiInterfaceType ||
        sup is! api_summary.ApiInterfaceType) {
      return false;
    }
    bool matches(api_summary.ApiInterfaceType candidate) =>
        candidate.name == sup.name &&
        _normalizeLibraryUri(candidate.libraryUri) ==
            _normalizeLibraryUri(sup.libraryUri) &&
        candidate.typeArguments.length == sup.typeArguments.length &&
        candidate.typeArguments.indexed.every(
          (entry) => isSubtype(entry.$2, sup.typeArguments[entry.$1]),
        );
    if (matches(sub)) return true;
    final uri = _normalizeLibraryUri(sub.libraryUri);
    if (uri == null) return false;
    final key = _DeclarationKey(name: sub.name, libraryUri: uri);
    final declaration = _classLikeDeclarations[key]?.declaration;
    if (declaration == null) return false;
    final arguments = _typeArgumentsOf(sub, declaration.typeParameters.keys);
    return _allSuperTypes(key).any((type) {
      final bound = _substituteType(type, arguments);
      return bound is api_summary.ApiInterfaceType && matches(bound);
    });
  }

  /// The `T` of [type] if it is a `FutureOr<T>`.
  api_summary.ApiType? _futureOrArgument(api_summary.ApiType type) =>
      switch (type) {
        api_summary.ApiInterfaceType(
          name: 'FutureOr',
          libraryUri: 'dart:async',
          :final typeArguments,
        )
            when typeArguments.length == 1 =>
          typeArguments.single,
        _ => null,
      };

  api_summary.ApiInterfaceType _future(
    api_summary.ApiType argument, {
    required bool isNullable,
  }) => api_summary.ApiInterfaceType(
    name: 'Future',
    libraryUri: 'dart:async',
    typeArguments: [argument],
    isNullable: isNullable,
  );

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
              defaultValue: parameter.defaultValue,
            ),
          )
          .toList(),
      typeParameterNames: _typeParameterNames(declaration.typeParameters),
      typeParameterBounds: _typeParameterBounds(declaration.typeParameters),
      type: declaration.kind == api_summary.ApiExecutableKind.constructor
          ? ExecutableType.constructor
          : ExecutableType.method,
      isStatic: declaration.isStatic,
      isConst:
          declaration.kind == api_summary.ApiExecutableKind.constructor &&
          declaration.isConst,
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
      // A type of another package, like `Duration` of `dart:core`, is never a
      // local declaration of the same name.
      if (!_isOwnLibrary(normalizedLibraryUri)) {
        return null;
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
      if (!_isOwnLibrary(normalizedLibraryUri)) {
        return null;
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

  bool _isOwnLibrary(String libraryUri) {
    if (libraryUri.startsWith('package:$packageName/')) {
      return true;
    }
    final uri = Uri.tryParse(libraryUri);
    return uri != null &&
        uri.isScheme('file') &&
        path.isWithin(packagePath, uri.toFilePath());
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

  List<TypeIdentifier?> _typeParameterBounds(
    Map<String, api_summary.ApiType?> typeParameters,
  ) {
    return [
      for (final bound in typeParameters.values)
        bound == null ? null : _typeIdentifierFromApiType(bound),
    ];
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
