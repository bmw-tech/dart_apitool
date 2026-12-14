part of '../api_summary_package_api_adapter.dart';

extension on api_summary.ApiDeclaration {
  bool get isExperimental =>
      _hasMetaContract(api_summary.MetaContract.experimental);

  bool get isVisibleForTesting =>
      _hasMetaContract(api_summary.MetaContract.visibleForTesting);

  bool _hasMetaContract(api_summary.MetaContract contract) {
    return facets.whereType<api_summary.MetaContractFacet>().any(
      (facet) => facet.contracts.contains(contract),
    );
  }
}

extension on api_summary.ApiLibrary {
  /// Whether the library itself is annotated (`@experimental library;`).
  bool get isExperimental =>
      facets.whereType<api_summary.MetaContractFacet>().any(
        (facet) =>
            facet.contracts.contains(api_summary.MetaContract.experimental),
      );
}

final class _AdaptedApiSummary {
  final List<InterfaceDeclaration> interfaceDeclarations;
  final List<ExecutableDeclaration> executableDeclarations;
  final List<FieldDeclaration> fieldDeclarations;
  final List<TypeAliasDeclaration> typeAliasDeclarations;
  final TypeHierarchy typeHierarchy;

  const _AdaptedApiSummary({
    required this.interfaceDeclarations,
    required this.executableDeclarations,
    required this.fieldDeclarations,
    required this.typeAliasDeclarations,
    required this.typeHierarchy,
  });
}

final class _DeclarationKey {
  final String name;
  final String libraryUri;

  const _DeclarationKey({required this.name, required this.libraryUri});

  @override
  bool operator ==(Object other) {
    return other is _DeclarationKey &&
        other.name == name &&
        other.libraryUri == libraryUri;
  }

  @override
  int get hashCode => Object.hash(name, libraryUri);
}

/// Declaration level traits of an interface that are copied unchanged into
/// the [InterfaceDeclaration].
final class _InterfaceTraits {
  final InterfaceKind kind;
  final bool isBase;
  final bool isInterface;
  final bool isFinal;
  final bool isMixinClass;
  final Set<String> sealedSubtypeNames;
  final bool hasNonPublicSealedSubtypes;
  final Set<String> superclassConstraintNames;
  final String? extendedTypeName;
  final String? extendedTypeFullLibraryName;
  final List<TypeIdentifier?> typeParameterBounds;

  const _InterfaceTraits({
    required this.kind,
    this.isBase = false,
    this.isInterface = false,
    this.isFinal = false,
    this.isMixinClass = false,
    this.sealedSubtypeNames = const {},
    this.hasNonPublicSealedSubtypes = false,
    this.superclassConstraintNames = const {},
    this.extendedTypeName,
    this.extendedTypeFullLibraryName,
    this.typeParameterBounds = const [],
  });
}

final class _InterfaceDraft {
  final String name;
  final bool isDeprecated;
  final bool isExperimental;
  final bool isSealed;
  final bool isAbstract;
  final List<String> typeParameterNames;
  final Set<String> superTypeNames;
  final List<ExecutableDeclaration> executableDeclarations;
  final List<FieldDeclaration> fieldDeclarations;
  final Set<String> entryPoints;
  final String relativePath;
  final String libraryUri;
  final List<_SourceExecutableData> sourceExecutables;
  final List<api_summary.ApiType> baseTypes;
  final api_summary.ApiType? superClassType;
  final List<api_summary.ApiType> mixedInTypes;
  final List<api_summary.ApiType> interfaceTypes;
  final api_summary.ApiType? extraHierarchyType;
  final _InterfaceTraits traits;

  const _InterfaceDraft({
    required this.name,
    required this.isDeprecated,
    required this.isExperimental,
    required this.isSealed,
    required this.isAbstract,
    required this.typeParameterNames,
    required this.superTypeNames,
    required this.executableDeclarations,
    required this.fieldDeclarations,
    required this.entryPoints,
    required this.relativePath,
    required this.libraryUri,
    required this.sourceExecutables,
    required this.baseTypes,
    this.superClassType,
    this.mixedInTypes = const [],
    this.interfaceTypes = const [],
    this.extraHierarchyType,
    required this.traits,
  });

  /// The types this draft inherits members from, the closest first.
  List<api_summary.ApiType> get inheritedTypes => [
    ?superClassType,
    ...mixedInTypes,
    ...interfaceTypes,
  ];

  InterfaceDeclaration toInterfaceDeclaration(Set<TypeUsage> typeUsages) {
    return InterfaceDeclaration(
      name: name,
      isDeprecated: isDeprecated,
      isExperimental: isExperimental,
      isSealed: isSealed,
      isAbstract: isAbstract,
      kind: traits.kind,
      isBase: traits.isBase,
      isInterface: traits.isInterface,
      isFinal: traits.isFinal,
      isMixinClass: traits.isMixinClass,
      sealedSubtypeNames: traits.sealedSubtypeNames,
      hasNonPublicSealedSubtypes: traits.hasNonPublicSealedSubtypes,
      superclassConstraintNames: traits.superclassConstraintNames,
      extendedTypeName: traits.extendedTypeName,
      extendedTypeFullLibraryName: traits.extendedTypeFullLibraryName,
      typeParameterBounds: traits.typeParameterBounds,
      typeUsages: typeUsages,
      typeParameterNames: typeParameterNames,
      superTypeNames: superTypeNames,
      executableDeclarations: executableDeclarations,
      fieldDeclarations: fieldDeclarations,
      entryPoints: entryPoints,
      relativePath: relativePath,
    );
  }

  _InterfaceDraft withInheritedMembers({
    required List<ExecutableDeclaration> executableDeclarations,
    required List<FieldDeclaration> fieldDeclarations,
    required List<_SourceExecutableData> sourceExecutables,
  }) {
    return _InterfaceDraft(
      name: name,
      isDeprecated: isDeprecated,
      isExperimental: isExperimental,
      isSealed: isSealed,
      isAbstract: isAbstract,
      typeParameterNames: typeParameterNames,
      superTypeNames: superTypeNames,
      executableDeclarations: executableDeclarations,
      fieldDeclarations: fieldDeclarations,
      entryPoints: entryPoints,
      relativePath: relativePath,
      libraryUri: libraryUri,
      sourceExecutables: [...this.sourceExecutables, ...sourceExecutables],
      baseTypes: baseTypes,
      superClassType: superClassType,
      mixedInTypes: mixedInTypes,
      interfaceTypes: interfaceTypes,
      extraHierarchyType: extraHierarchyType,
      traits: traits,
    );
  }

  _InterfaceDraft mergeWith(_InterfaceDraft other) {
    return _InterfaceDraft(
      name: name,
      isDeprecated: isDeprecated || other.isDeprecated,
      isExperimental: isExperimental || other.isExperimental,
      isSealed: isSealed || other.isSealed,
      isAbstract: isAbstract || other.isAbstract,
      typeParameterNames: typeParameterNames,
      superTypeNames: {...superTypeNames, ...other.superTypeNames},
      executableDeclarations: executableDeclarations,
      fieldDeclarations: fieldDeclarations,
      entryPoints: {...entryPoints, ...other.entryPoints},
      relativePath: relativePath,
      libraryUri: libraryUri,
      sourceExecutables: sourceExecutables,
      baseTypes: baseTypes,
      superClassType: superClassType ?? other.superClassType,
      mixedInTypes: [...mixedInTypes, ...other.mixedInTypes],
      interfaceTypes: interfaceTypes,
      extraHierarchyType: extraHierarchyType ?? other.extraHierarchyType,
      traits: traits,
    );
  }

  _InterfaceDraft withEntryPoints(Set<String> updatedEntryPoints) {
    return _InterfaceDraft(
      name: name,
      isDeprecated: isDeprecated,
      isExperimental: isExperimental,
      isSealed: isSealed,
      isAbstract: isAbstract,
      typeParameterNames: typeParameterNames,
      superTypeNames: superTypeNames,
      executableDeclarations: executableDeclarations,
      fieldDeclarations: fieldDeclarations,
      entryPoints: updatedEntryPoints,
      relativePath: relativePath,
      libraryUri: libraryUri,
      sourceExecutables: sourceExecutables,
      baseTypes: baseTypes,
      superClassType: superClassType,
      mixedInTypes: mixedInTypes,
      interfaceTypes: interfaceTypes,
      extraHierarchyType: extraHierarchyType,
      traits: traits,
    );
  }
}

final class _SourceExecutableData {
  /// The executable as it is declared.
  final api_summary.ApiExecutable declaration;

  /// [declaration] as a member of the type that has it, i.e. with the type
  /// arguments that type passes to the declaring type.
  final api_summary.ApiExecutable memberDeclaration;

  /// The type that declares [declaration], also for an inherited member.
  final String ownerName;
  final String ownerLibraryUri;

  _SourceExecutableData({
    required this.declaration,
    required this.ownerName,
    required this.ownerLibraryUri,
  }) : memberDeclaration = declaration;

  _SourceExecutableData._inherited({
    required this.declaration,
    required this.memberDeclaration,
    required this.ownerName,
    required this.ownerLibraryUri,
  });

  /// This executable as a member of a subtype that binds the type parameters
  /// of the current type to [typeArguments].
  _SourceExecutableData inheritedWith(
    Map<String, api_summary.ApiType> typeArguments,
  ) {
    return _SourceExecutableData._inherited(
      declaration: declaration,
      memberDeclaration: _substituteExecutable(
        memberDeclaration,
        typeArguments,
      ),
      ownerName: ownerName,
      ownerLibraryUri: ownerLibraryUri,
    );
  }
}

final class _FieldAccumulator {
  final String name;
  final String relativePath;
  final Set<String> entryPoints;

  String typeName = 'dynamic';
  String? typeFullLibraryName;
  bool isDeprecated = false;
  bool isExperimental = false;
  bool isStatic = false;
  bool isConst = false;
  bool isEnumValue = false;
  bool isReadable = false;
  bool isWriteable = false;
  String? constantValue;

  _FieldAccumulator({
    required this.name,
    required this.relativePath,
    required this.entryPoints,
  });

  void addExecutable(api_summary.ApiExecutable executable) {
    isDeprecated = isDeprecated || executable.isDeprecated;
    isExperimental = isExperimental || executable.isExperimental;
    isStatic = isStatic || executable.isStatic;
    isConst = isConst || executable.isConst;
    isEnumValue = isEnumValue || executable.isEnumConstant;

    switch (executable.kind) {
      case api_summary.ApiExecutableKind.getter:
        isReadable = true;
        typeName = _renderType(executable.returnType);
        typeFullLibraryName = _libraryUriFromType(executable.returnType);
        constantValue = executable.constantValue;
      case api_summary.ApiExecutableKind.setter:
        isWriteable = true;
        // The getter determines the type of the field.
        if (!isReadable && executable.parameters.isNotEmpty) {
          typeName = _renderType(executable.parameters.first.type);
          typeFullLibraryName = _libraryUriFromType(
            executable.parameters.first.type,
          );
        }
      default:
        break;
    }
  }

  FieldDeclaration build() {
    return FieldDeclaration(
      typeName: typeName,
      typeFullLibraryName: typeFullLibraryName,
      name: name,
      isDeprecated: isDeprecated,
      isStatic: isStatic,
      isConst: isConst,
      isEnumValue: isEnumValue,
      isExperimental: isExperimental,
      entryPoints: entryPoints,
      relativePath: relativePath,
      isReadable: isReadable,
      isWriteable: isWriteable,
      constantValue: constantValue,
    );
  }
}
