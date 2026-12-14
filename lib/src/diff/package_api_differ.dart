import 'dart:math';

import 'package:collection/collection.dart';
import 'package:lumberdash/lumberdash.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:stack/stack.dart';
import 'package:tuple/tuple.dart';

import '../model/model.dart';
import '../errors/errors.dart';
import 'api_change.dart';
import 'api_change_code.dart';
import 'api_change_type.dart';
import 'package_api_diff_result.dart';
import 'package_api_differ_options.dart';

/// can calculate a diff between two PackageApis
class PackageApiDiffer {
  final PackageApiDifferOptions options;

  PackageApiDiffer({
    this.options = const PackageApiDifferOptions(
      ignoreTypeParameterNameChanges: true,
    ),
  });

  /// calculates a diff between [oldApi] and [newApi]
  PackageApiDiffResult diff({
    required PackageApi oldApi,
    required PackageApi newApi,
  }) {
    if (oldApi.packageName != newApi.packageName) {
      throw PackageApiDiffError(
        message:
            'Got different packages. Can\'t create diff. Old Package = "${oldApi.packageName}", New Package = "${newApi.packageName}"',
      );
    }

    if (!SetEquality<PackageApiSemantics>().equals(
      oldApi.semantics,
      newApi.semantics,
    )) {
      throw PackageApiDiffError(
        message:
            'Given models have different semantics. Old Package: ${oldApi.semantics}, New Package: ${newApi.semantics}',
      );
    }

    final mergedTypeHierarchy = _mergeTypeHierarchy(
      base: newApi.typeHierarchy,
      filler: oldApi.typeHierarchy,
    );

    try {
      final memberRules = _calculateMemberRules(
        oldApi.interfaceDeclarations,
        oldApi.typeAliasDeclarations,
      );
      final swaps = _findTypeAliasInterfaceSwaps(oldApi, newApi);
      final changes = [
        ..._calculateInterfacesDiff(
          oldApi.interfaceDeclarations,
          newApi.interfaceDeclarations,
          Stack<Declaration>(),
          isExperimental: false,
          typeHierarchy: mergedTypeHierarchy,
          memberRules: memberRules,
          swaps: swaps,
        ),
        ..._calculateTypeAliasesDiff(
          oldApi.typeAliasDeclarations,
          newApi.typeAliasDeclarations,
          Stack<Declaration>(),
          typeHierarchy: mergedTypeHierarchy,
          swaps: swaps,
        ),
        ..._calculateExecutablesDiff(
          oldApi.executableDeclarations,
          newApi.executableDeclarations,
          Stack<Declaration>(),
          isExperimental: false,
          typeHierarchy: mergedTypeHierarchy,
        ),
        ..._calculateFieldsDiff(
          oldApi.fieldDeclarations,
          newApi.fieldDeclarations,
          Stack<Declaration>(),
          isExperimental: false,
          typeHierarchy: mergedTypeHierarchy,
        ),
        ..._calculateIOSPlatformConstraintsDiff(
          oldApi.iosPlatformConstraints,
          newApi.iosPlatformConstraints,
          isExperimental: false,
        ),
        ..._calculateAndroidPlatformConstraintsDiff(
          oldApi.androidPlatformConstraints,
          newApi.androidPlatformConstraints,
          isExperimental: false,
        ),
        ..._calculateSdkDiff(
          oldApi,
          newApi,
          isExperimental: false,
          doCheckSdkVersion: options.doCheckSdkVersion,
        ),
        ..._calculatePackageDependenciesDiff(
          oldApi,
          newApi,
          isExperimental: false,
        ),
      ];

      return PackageApiDiffResult()..addApiChanges(changes);
    } on Object catch (e, t) {
      throw PackageApiDiffError(
        message: 'Error while creating the diff: $e $t',
      );
    }
  }

  TypeHierarchy _mergeTypeHierarchy({
    required TypeHierarchy base,
    required TypeHierarchy filler,
  }) {
    final merged = base.clone();

    // add types that were known in the old hierarchy but are no longer known in the new hierarchy
    for (final oldTypeId in filler.registeredTypes) {
      if (!merged.containsType(oldTypeId)) {
        final baseTypes = filler.baseTypesOf(oldTypeId);
        merged.registerType(oldTypeId, baseTypes ?? {});
      }
    }

    return merged;
  }

  /// Determines for every interface of the old API how external code can
  /// use its instance members (see [_MemberRules]).
  Map<InterfaceDeclaration, _MemberRules> _calculateMemberRules(
    List<InterfaceDeclaration> interfaces,
    List<TypeAliasDeclaration> typeAliases,
  ) {
    // private declarations can only be referred to by name through a public
    // type alias. Otherwise external code can neither create, implement,
    // extend nor mix them in.
    final aliasedTypeNames = {
      for (final typeAlias in typeAliases)
        _baseTypeName(typeAlias.aliasedTypeName),
    };
    bool isNameable(InterfaceDeclaration interface) =>
        !interface.name.startsWith('_') ||
        aliasedTypeNames.contains(interface.name);

    final interfacesByName = <String, List<InterfaceDeclaration>>{};
    for (final interface in interfaces) {
      interfacesByName.putIfAbsent(interface.name, () => []).add(interface);
    }

    // For sealed declarations the public subtypes decide how external code
    // can use the members. A missing subtype is treated conservatively.
    bool anySealedSubtype(
      InterfaceDeclaration sealed,
      Set<InterfaceDeclaration> visited,
      bool Function(InterfaceDeclaration, Set<InterfaceDeclaration>) test,
    ) {
      for (final subtypeName in sealed.sealedSubtypeNames) {
        final subtypes = interfacesByName[subtypeName];
        if (subtypes == null || subtypes.isEmpty) {
          return true;
        }
        if (subtypes.any(
          (subtype) =>
              !visited.contains(subtype) &&
              test(subtype, {...visited, subtype}),
        )) {
          return true;
        }
      }
      return false;
    }

    bool canMembersBeOverridden(
      InterfaceDeclaration interface,
      Set<InterfaceDeclaration> visited,
    ) {
      if (!isNameable(interface)) {
        return false;
      }
      if (interface.isSealed) {
        return anySealedSubtype(interface, visited, canMembersBeOverridden);
      }
      return interface.canBeImplemented ||
          interface.canBeExtended ||
          interface.canBeMixedIn;
    }

    bool isAddingMembersBreaking(
      InterfaceDeclaration interface,
      Set<InterfaceDeclaration> visited,
    ) {
      if (!isNameable(interface)) {
        return false;
      }
      if (interface.isSealed) {
        return anySealedSubtype(interface, visited, isAddingMembersBreaking);
      }
      if (interface.canBeImplemented) {
        // implementers have to implement every new member
        return true;
      }
      // subtypes created with `extends` or `with` inherit new concrete
      // members but have to implement new abstract members. The model doesn't
      // know if a member is abstract, so this is only safe if the declaration
      // can't have abstract members.
      final mayHaveAbstractMembers =
          interface.isAbstract ||
          interface.kind == InterfaceKind.mixinDeclaration;
      return (interface.canBeExtended || interface.canBeMixedIn) &&
          mayHaveAbstractMembers;
    }

    return Map.identity()..addEntries(
      interfaces.map(
        (interface) => MapEntry(
          interface,
          _MemberRules(
            isAddingInstanceMembersBreaking:
                !options.doIgnoreRequiredness &&
                isAddingMembersBreaking(interface, {interface}),
            canInstanceMembersBeOverridden:
                !options.doIgnoreRequiredness &&
                canMembersBeOverridden(interface, {interface}),
            canConstructorsBeCalled: isNameable(interface),
          ),
        ),
      ),
    );
  }

  /// Finds interfaces that got replaced by type aliases (and vice versa)
  /// without changing the type that is referred to by the name.
  _TypeAliasInterfaceSwaps _findTypeAliasInterfaceSwaps(
    PackageApi oldApi,
    PackageApi newApi,
  ) {
    final swaps = _TypeAliasInterfaceSwaps();
    bool hasInterfaceNamed(PackageApi api, String name) =>
        api.interfaceDeclarations.any((i) => i.name == name);
    bool hasTypeAliasNamed(PackageApi api, String name) =>
        api.typeAliasDeclarations.any((t) => t.name == name);
    InterfaceDeclaration? singleInterfaceNamed(PackageApi api, String name) {
      final candidates = api.interfaceDeclarations.where((i) => i.name == name);
      return candidates.length == 1 ? candidates.single : null;
    }

    // class -> typedef: `class OldName` became `typedef OldName = NewName;`
    for (final newTypeAlias in newApi.typeAliasDeclarations) {
      final oldInterface = singleInterfaceNamed(oldApi, newTypeAlias.name);
      if (oldInterface == null ||
          hasInterfaceNamed(newApi, newTypeAlias.name) ||
          hasTypeAliasNamed(oldApi, newTypeAlias.name)) {
        continue;
      }
      final aliasedInterface = newTypeAlias.isFunctionTypeAlias
          ? null
          : singleInterfaceNamed(
              newApi,
              _baseTypeName(newTypeAlias.aliasedTypeName),
            );
      swaps.interfacesReplacedByTypeAliases[oldInterface] = (
        typeAlias: newTypeAlias,
        aliasedInterface: aliasedInterface,
      );
    }

    // typedef -> class: `typedef C = _C;` became `class C`
    for (final oldTypeAlias in oldApi.typeAliasDeclarations) {
      final newInterface = singleInterfaceNamed(newApi, oldTypeAlias.name);
      if (newInterface == null ||
          hasInterfaceNamed(oldApi, oldTypeAlias.name) ||
          hasTypeAliasNamed(newApi, oldTypeAlias.name)) {
        continue;
      }
      final aliasedTypeName = _baseTypeName(oldTypeAlias.aliasedTypeName);
      // only an alias of a type that can't be referred to by other means can
      // be replaced by a class without breaking existing subtype
      // relationships
      final isCompatible =
          !oldTypeAlias.isFunctionTypeAlias &&
          aliasedTypeName.startsWith('_') &&
          !hasInterfaceNamed(newApi, aliasedTypeName);
      final aliasedInterface = isCompatible
          ? singleInterfaceNamed(oldApi, aliasedTypeName)
          : null;
      swaps.typeAliasesReplacedByInterfaces[oldTypeAlias] = (
        interface: newInterface,
        aliasedInterface: aliasedInterface,
        isCompatible: isCompatible,
      );
    }
    return swaps;
  }

  /// returns the name of the given type without type arguments and nullability
  static String _baseTypeName(String typeName) {
    var result = typeName;
    final genericStart = result.indexOf('<');
    if (genericStart != -1) {
      result = result.substring(0, genericStart);
    }
    if (result.endsWith('?')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  String _interfaceNameWithoutNamespace(String fullName) {
    final lastDotIndex = fullName.lastIndexOf('.');
    if (lastDotIndex == -1) {
      return fullName;
    }
    return fullName.substring(lastDotIndex + 1);
  }

  List<ApiChange> _calculateInterfacesDiff(
    List<InterfaceDeclaration> oldInterfaces,
    List<InterfaceDeclaration> newInterfaces,
    Stack<Declaration> context, {
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
    required Map<InterfaceDeclaration, _MemberRules> memberRules,
    required _TypeAliasInterfaceSwaps swaps,
  }) {
    // interfaces that got replaced by a type alias (or the other way round)
    // are compared with the interface the name refers to now
    final swappedMatches = <InterfaceDeclaration, InterfaceDeclaration>{};
    for (final MapEntry(key: oldInterface, :value)
        in swaps.interfacesReplacedByTypeAliases.entries) {
      if (value.aliasedInterface != null) {
        swappedMatches[oldInterface] = value.aliasedInterface!;
      }
    }
    for (final value in swaps.typeAliasesReplacedByInterfaces.values) {
      if (value.aliasedInterface != null) {
        swappedMatches[value.aliasedInterface!] = value.interface;
      }
    }
    final swappedOldInterfaces = {
      ...swaps.interfacesReplacedByTypeAliases.keys,
      ...swappedMatches.keys,
    };
    final swappedNewInterfaces = {
      for (final newInterface in swappedMatches.values)
        if (!oldInterfaces.any((i) => i.name == newInterface.name))
          newInterface,
      for (final value in swaps.typeAliasesReplacedByInterfaces.values)
        value.interface,
    };

    final interfaceListDiff = _diffIterables<InterfaceDeclaration>(
      oldInterfaces.where((i) => !swappedOldInterfaces.contains(i)),
      newInterfaces.where((i) => !swappedNewInterfaces.contains(i)),
      (oldInterface, newInterface) {
        // if the names are not the same, we already have a mismatch
        if (_interfaceNameWithoutNamespace(oldInterface.name) !=
            _interfaceNameWithoutNamespace(newInterface.name)) {
          return false;
        }

        // we need to do additional checks as we might have naming conflicts otherwise

        // if the entry points are the same (and not empty), then we can assume that the interfaces are the same (independent of their relative path)
        if (SetEquality<String>().equals(
              oldInterface.entryPoints,
              newInterface.entryPoints,
            ) &&
            (oldInterface.entryPoints ?? {}).isNotEmpty) {
          return true;
        }

        // here the name is equal but we have different (or no) entry points.
        // to support detection of entry point changes we consider the interfaces equal if they have the same relative path
        // (only works for top level elements)
        if (context.isEmpty &&
            oldInterface.relativePath == newInterface.relativePath) {
          return true;
        }

        // if we are here then we only consider the interfaces equal (by name) if they are not top-level
        return context.isNotEmpty;
      },
    );
    final changes = <ApiChange>[];
    for (final MapEntry(key: oldInterface, value: newInterface) in [
      ...interfaceListDiff.matches.entries,
      ...swappedMatches.entries,
    ]) {
      changes.addAll(
        _calculateInterfaceDiff(
          oldInterface,
          newInterface,
          context,
          isExperimental: newInterface.isExperimental || isExperimental,
          typeHierarchy: typeHierarchy,
          memberRules: memberRules[oldInterface] ?? _MemberRules.callerOnly,
        ),
      );
    }
    for (final removedInterface in interfaceListDiff.remainingOld) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ci01,
          affectedDeclaration: removedInterface,
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.remove,
          isExperimental: removedInterface.isExperimental || isExperimental,
          changeDescription: 'Interface "${removedInterface.name}" removed',
        ),
      );
    }
    for (final addedInterface in interfaceListDiff.remainingNew) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ci02,
          affectedDeclaration: addedInterface,
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.addCompatibleMinor,
          isExperimental: isExperimental,
          changeDescription: 'Interface "${addedInterface.name}" added',
        ),
      );
    }
    return changes;
  }

  List<ApiChange> _calculateInterfaceDiff(
    InterfaceDeclaration oldInterface,
    InterfaceDeclaration newInterface,
    Stack<Declaration> context, {
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
    required _MemberRules memberRules,
  }) {
    return _executeInContext(context, newInterface, (context) {
      final changes = [
        ..._calculateExecutablesDiff(
          oldInterface.executableDeclarations,
          newInterface.executableDeclarations,
          context,
          memberRules: memberRules,
          isExperimental: isExperimental,
          typeHierarchy: typeHierarchy,
        ),
        ..._calculateFieldsDiff(
          oldInterface.fieldDeclarations,
          newInterface.fieldDeclarations,
          context,
          memberRules: memberRules,
          isExperimental: isExperimental,
          typeHierarchy: typeHierarchy,
        ),
        ..._calculateSuperTypesDiff(
          oldInterface.superTypeNames,
          newInterface.superTypeNames,
          context,
          isExperimental: isExperimental,
        ),
        ..._calculateTypeParametersDiff(
          oldInterface.typeParameterNames,
          newInterface.typeParameterNames,
          context,
          oldTypeParameterBounds: oldInterface.typeParameterBounds,
          newTypeParameterBounds: newInterface.typeParameterBounds,
          isExperimental: isExperimental,
          typeHierarchy: typeHierarchy,
        ),
        ..._calculateInterfaceKindAndModifiersDiff(
          oldInterface,
          newInterface,
          context,
          isExperimental: isExperimental,
        ),
        ..._calculateSealedSubtypesDiff(
          oldInterface,
          newInterface,
          context,
          isExperimental: isExperimental,
        ),
        ..._calculateMixinConstraintsDiff(
          oldInterface,
          newInterface,
          context,
          isExperimental: isExperimental,
        ),
        ..._calculateExtendedTypeDiff(
          oldInterface,
          newInterface,
          context,
          isExperimental: isExperimental,
          typeHierarchy: typeHierarchy,
        ),
        ..._calculateEntryPointsDiff(
          oldInterface.entryPoints,
          newInterface.entryPoints,
          context,
          isExperimental: isExperimental,
        ),
      ];

      _comparePropertiesAndAddChange(
        oldInterface.isDeprecated,
        newInterface.isDeprecated,
        context,
        newInterface,
        'Deprecated Flag changed. ${oldInterface.isDeprecated} -> ${newInterface.isDeprecated}',
        changes,
        isCompatibleChange: true,
        changeCode: ApiChangeCode.ci09,
        isExperimental: isExperimental,
      );
      _comparePropertiesAndAddChange(
        oldInterface.isExperimental,
        newInterface.isExperimental,
        context,
        newInterface,
        'Experimental Flag changed. ${oldInterface.isExperimental} -> ${newInterface.isExperimental}',
        changes,
        isCompatibleChange: !newInterface
            .isExperimental, //this is only non-breaking if the experimental flag is removed or the interface is experimental
        changeCode: ApiChangeCode.ci10,
        isExperimental:
            false, //we don't pass the experimental flag here because this would cause in a non-breaking change when the flag is added
      );
      _comparePropertiesAndAddChange(
        oldInterface.isSealed,
        newInterface.isSealed,
        context,
        newInterface,
        'Sealed Flag changed. ${oldInterface.isSealed} -> ${newInterface.isSealed}',
        changes,
        // adding `sealed` prevents external subtypes. Removing it breaks
        // exhaustive `switch`es over the subtypes, which are only possible if
        // all subtypes are public.
        isCompatibleChange:
            !newInterface.isSealed && oldInterface.hasNonPublicSealedSubtypes,
        changeCode: ApiChangeCode.ci11,
        isExperimental: isExperimental,
      );

      return changes;
    });
  }

  List<ApiChange> _calculateInterfaceKindAndModifiersDiff(
    InterfaceDeclaration oldInterface,
    InterfaceDeclaration newInterface,
    Stack<Declaration> context, {
    required bool isExperimental,
  }) {
    final changes = <ApiChange>[];
    if (oldInterface.kind != newInterface.kind) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ci13,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.changeBreaking,
          isExperimental: isExperimental,
          changeDescription:
              'Declaration changed from "${oldInterface.modifierDescription}" to "${newInterface.modifierDescription}"',
        ),
      );
      return changes;
    }
    if (oldInterface.kind != InterfaceKind.classDeclaration &&
        oldInterface.kind != InterfaceKind.mixinDeclaration) {
      return changes;
    }
    // changes of `sealed` are handled separately (CI11)
    if (!oldInterface.isSealed && !newInterface.isSealed) {
      final modifiersChanged =
          oldInterface.isBase != newInterface.isBase ||
          oldInterface.isInterface != newInterface.isInterface ||
          oldInterface.isFinal != newInterface.isFinal ||
          oldInterface.isMixinClass != newInterface.isMixinClass;
      if (modifiersChanged) {
        // the change is only breaking if external code loses the ability to
        // implement, extend or mix in the declaration
        final losesCapability =
            (oldInterface.canBeImplemented && !newInterface.canBeImplemented) ||
            (oldInterface.canBeExtended && !newInterface.canBeExtended) ||
            (oldInterface.canBeMixedIn && !newInterface.canBeMixedIn);
        changes.add(
          ApiChange(
            changeCode: ApiChangeCode.ci13,
            affectedDeclaration: context.top(),
            contextTrace: _contextTraceFromStack(context),
            type: losesCapability
                ? ApiChangeType.changeBreaking
                : ApiChangeType.changeCompatibleMinor,
            isExperimental: isExperimental,
            changeDescription:
                'Class modifiers changed from "${oldInterface.modifierDescription}" to "${newInterface.modifierDescription}"',
          ),
        );
      }
    }
    if (oldInterface.kind == InterfaceKind.classDeclaration &&
        !oldInterface.isSealed &&
        !newInterface.isSealed &&
        oldInterface.isAbstract != newInterface.isAbstract) {
      // making a class abstract breaks calls of its generative constructors.
      // The model doesn't distinguish generative and factory constructors so
      // any remaining public constructor is treated as generative.
      final hasPublicConstructor = newInterface.executableDeclarations.any(
        (e) => e.type == ExecutableType.constructor,
      );
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ci14,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: !newInterface.isAbstract
              ? ApiChangeType.changeCompatibleMinor
              : hasPublicConstructor
              ? ApiChangeType.changeBreaking
              : ApiChangeType.changeCompatiblePatch,
          isExperimental: isExperimental,
          changeDescription: newInterface.isAbstract
              ? 'Class became abstract${hasPublicConstructor ? ' (public constructors can no longer be used to create instances)' : ''}'
              : 'Class is no longer abstract',
        ),
      );
    }
    return changes;
  }

  List<ApiChange> _calculateSealedSubtypesDiff(
    InterfaceDeclaration oldInterface,
    InterfaceDeclaration newInterface,
    Stack<Declaration> context, {
    required bool isExperimental,
  }) {
    if (!oldInterface.isSealed || !newInterface.isSealed) {
      return const [];
    }
    // external code can only `switch` exhaustively over the subtypes of a
    // sealed declaration if all of them are public
    final canBeSwitchedExhaustively = !oldInterface.hasNonPublicSealedSubtypes;
    ApiChange change(String description, {required bool isBreaking}) =>
        ApiChange(
          changeCode: ApiChangeCode.ci15,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: isBreaking
              ? ApiChangeType.changeBreaking
              : ApiChangeType.changeCompatibleMinor,
          isExperimental: isExperimental,
          changeDescription: description,
        );
    final changes = <ApiChange>[];
    final oldSubtypes = oldInterface.sealedSubtypeNames;
    final newSubtypes = newInterface.sealedSubtypeNames;
    for (final added in newSubtypes.difference(oldSubtypes).sorted()) {
      changes.add(
        change(
          'Subtype "$added" of sealed "${newInterface.name}" added${canBeSwitchedExhaustively ? ' (breaks exhaustive switches)' : ''}',
          isBreaking: canBeSwitchedExhaustively,
        ),
      );
    }
    for (final removed in oldSubtypes.difference(newSubtypes).sorted()) {
      changes.add(
        change(
          'Subtype "$removed" of sealed "${newInterface.name}" removed',
          isBreaking: false,
        ),
      );
    }
    if (oldInterface.hasNonPublicSealedSubtypes !=
        newInterface.hasNonPublicSealedSubtypes) {
      changes.add(
        change(
          newInterface.hasNonPublicSealedSubtypes
              ? 'Non-public subtype of sealed "${newInterface.name}" added (breaks exhaustive switches)'
              : 'Sealed "${newInterface.name}" no longer has non-public subtypes',
          isBreaking: newInterface.hasNonPublicSealedSubtypes,
        ),
      );
    }
    return changes;
  }

  List<ApiChange> _calculateMixinConstraintsDiff(
    InterfaceDeclaration oldInterface,
    InterfaceDeclaration newInterface,
    Stack<Declaration> context, {
    required bool isExperimental,
  }) {
    if (oldInterface.kind != InterfaceKind.mixinDeclaration ||
        newInterface.kind != InterfaceKind.mixinDeclaration) {
      return const [];
    }
    // removed constraints are reported as removed super types (CI05)
    return [
      for (final added
          in newInterface.superclassConstraintNames
              .difference(oldInterface.superclassConstraintNames)
              .sorted())
        ApiChange(
          changeCode: ApiChangeCode.ci16,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.addBreaking,
          isExperimental: isExperimental,
          changeDescription: 'Superclass constraint "$added" added',
        ),
    ];
  }

  List<ApiChange> _calculateExtendedTypeDiff(
    InterfaceDeclaration oldInterface,
    InterfaceDeclaration newInterface,
    Stack<Declaration> context, {
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    final oldExtendedType = oldInterface.extendedTypeName;
    final newExtendedType = newInterface.extendedTypeName;
    if (oldExtendedType == null ||
        newExtendedType == null ||
        oldExtendedType == newExtendedType) {
      return const [];
    }
    // the extension still applies to all existing receivers if the new
    // extended type is a supertype of the old one
    final isWidened = typeHierarchy.isCompatibleReplacement(
      oldTypeIdentifier: TypeIdentifier.fromNameAndLibraryPath(
        typeName: oldExtendedType,
        libraryPath: oldInterface.extendedTypeFullLibraryName,
      ),
      newTypeIdentifier: TypeIdentifier.fromNameAndLibraryPath(
        typeName: newExtendedType,
        libraryPath: newInterface.extendedTypeFullLibraryName,
      ),
      isTypePassedIn: true,
    );
    return [
      ApiChange(
        changeCode: ApiChangeCode.ci17,
        affectedDeclaration: context.top(),
        contextTrace: _contextTraceFromStack(context),
        type: isWidened
            ? ApiChangeType.changeCompatibleMinor
            : ApiChangeType.changeBreaking,
        isExperimental: isExperimental,
        changeDescription:
            'Extended type changed from "$oldExtendedType" to "$newExtendedType"',
      ),
    ];
  }

  List<ApiChange> _calculateExecutablesDiff(
    List<ExecutableDeclaration> oldExecutables,
    List<ExecutableDeclaration> newExecutables,
    Stack<Declaration> context, {
    _MemberRules memberRules = _MemberRules.callerOnly,
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    final executableListDiff = _diffIterables<ExecutableDeclaration>(
      oldExecutables,
      newExecutables,
      (oldEx, newEx) =>
          // for top level elements we have to consider the path as well as we might run into duplicate namings otherwise
          oldEx.name == newEx.name &&
          (context.isNotEmpty || oldEx.relativePath == newEx.relativePath),
    );
    final changes = <ApiChange>[];
    for (final oldEx in executableListDiff.matches.keys) {
      final newEx = executableListDiff.matches[oldEx]!;
      changes.addAll(
        _calculateExecutableDiff(
          oldEx,
          newEx,
          context,
          memberRules: memberRules,
          isExperimental: newEx.isExperimental || isExperimental,
          typeHierarchy: typeHierarchy,
        ),
      );
    }
    for (final removedExecutable in executableListDiff.remainingOld) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ce10,
          affectedDeclaration: removedExecutable,
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.remove,
          isExperimental: removedExecutable.isExperimental || isExperimental,
          changeDescription:
              '${_getExecutableTypeName(removedExecutable.type, context.isNotEmpty)} "${removedExecutable.name}" removed',
        ),
      );
    }
    for (final addedExecutable in executableListDiff.remainingNew) {
      final isRequired =
          memberRules.isAddingInstanceMembersBreaking &&
          _isInstanceMember(addedExecutable);
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ce11,
          affectedDeclaration: addedExecutable,
          contextTrace: _contextTraceFromStack(context),
          type: isRequired
              ? ApiChangeType.addBreaking
              : ApiChangeType.addCompatibleMinor,
          isExperimental: isExperimental,
          changeDescription:
              '${_getExecutableTypeName(addedExecutable.type, context.isNotEmpty)} "${addedExecutable.name}" added${isRequired ? ' (required)' : ''}',
        ),
      );
    }
    return changes;
  }

  /// whether [executable] is an instance member (an instance method, getter
  /// or setter) that subtypes inherit and can override
  static bool _isInstanceMember(ExecutableDeclaration executable) =>
      !executable.isStatic && executable.type != ExecutableType.constructor;

  String _getExecutableTypeName(ExecutableType type, bool inInterfaceContext) {
    switch (type) {
      case ExecutableType.constructor:
        return 'Constructor';
      case ExecutableType.method:
        return inInterfaceContext ? 'Method' : 'Function';
    }
  }

  List<ApiChange> _calculateExecutableDiff(
    ExecutableDeclaration oldExecutable,
    ExecutableDeclaration newExecutable,
    Stack<Declaration> context, {
    _MemberRules memberRules = _MemberRules.callerOnly,
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    return _executeInContext(context, newExecutable, (context) {
      // the signature of a member that can be overridden externally can't
      // change in any direction: callers need it to accept at least as much
      // and to return at most as much, overrides need the opposite
      final isOverridable =
          memberRules.canInstanceMembersBeOverridden &&
          _isInstanceMember(oldExecutable) &&
          _isInstanceMember(newExecutable);
      // type parameters introduced to a non generic function get inferred by
      // existing callers. Their bound is what callers have to pass.
      final introducedTypeParameters = <String, TypeIdentifier>{
        if (oldExecutable.typeParameterNames.isEmpty)
          for (final (index, name) in newExecutable.typeParameterNames.indexed)
            name:
                newExecutable.typeParameterBounds.elementAtOrNull(index) ??
                _topType,
      };
      final changes = [
        ..._calculateParametersDiff(
          oldExecutable.parameters,
          newExecutable.parameters,
          context,
          isOverridable: isOverridable,
          introducedTypeParameters: introducedTypeParameters,
          isExperimental: isExperimental,
          typeHierarchy: typeHierarchy,
        ),
        ..._calculateTypeParametersDiff(
          oldExecutable.typeParameterNames,
          newExecutable.typeParameterNames,
          context,
          oldTypeParameterBounds: oldExecutable.typeParameterBounds,
          newTypeParameterBounds: newExecutable.typeParameterBounds,
          isOverridable: isOverridable,
          isExecutable: true,
          isExperimental: isExperimental,
          typeHierarchy: typeHierarchy,
        ),
      ];
      _comparePropertiesAndAddChange(
        oldExecutable.isDeprecated,
        newExecutable.isDeprecated,
        context,
        newExecutable,
        'Deprecated Flag changed. ${oldExecutable.isDeprecated} -> ${newExecutable.isDeprecated}',
        changes,
        isCompatibleChange: true,
        changeCode: ApiChangeCode.ce13,
        isExperimental: isExperimental,
      );
      _comparePropertiesAndAddChange(
        oldExecutable.isExperimental,
        newExecutable.isExperimental,
        context,
        newExecutable,
        'Experimental Flag changed. ${oldExecutable.isExperimental} -> ${newExecutable.isExperimental}',
        changes,
        isCompatibleChange: !newExecutable
            .isExperimental, //this is only non-breaking if the experimental flag is removed or if we are in an experimental context
        changeCode: ApiChangeCode.ce15,
        isExperimental:
            false, //we don't pass the experimental flag here because this would cause in a non-breaking change when the flag is added
      );

      // the return type of a constructor is its class, which is compared
      // separately
      if (oldExecutable.type != ExecutableType.constructor ||
          newExecutable.type != ExecutableType.constructor) {
        _comparePropertiesAndAddChange(
          oldExecutable.returnTypeName,
          newExecutable.returnTypeName,
          context,
          newExecutable,
          'Return type changed. ${oldExecutable.returnTypeName} -> ${newExecutable.returnTypeName}',
          changes,
          isCompatibleChange:
              !isOverridable &&
              typeHierarchy.isCompatibleReplacement(
                oldTypeIdentifier: TypeIdentifier.fromNameAndLibraryPath(
                  typeName: oldExecutable.returnTypeName,
                  libraryPath: oldExecutable.returnTypeFullLibraryName,
                ),
                newTypeIdentifier: _resolveIntroducedTypeParameter(
                  TypeIdentifier.fromNameAndLibraryPath(
                    typeName: newExecutable.returnTypeName,
                    libraryPath: newExecutable.returnTypeFullLibraryName,
                  ),
                  introducedTypeParameters,
                ),
                isTypePassedIn: false,
              ),
          changeCode: ApiChangeCode.ce09,
          isExperimental: isExperimental,
        );
      }
      if (oldExecutable.type == ExecutableType.constructor &&
          newExecutable.type == ExecutableType.constructor) {
        // `const` constructors can be used in constant expressions
        _comparePropertiesAndAddChange(
          oldExecutable.isConst,
          newExecutable.isConst,
          context,
          newExecutable,
          newExecutable.isConst
              ? 'Constructor became const'
              : 'Const modifier of constructor removed',
          changes,
          isCompatibleChange:
              newExecutable.isConst || !memberRules.canConstructorsBeCalled,
          changeCode: ApiChangeCode.ce18,
          isExperimental: isExperimental,
        );
      }
      _comparePropertiesAndAddChange(
        oldExecutable.isStatic,
        newExecutable.isStatic,
        context,
        newExecutable,
        'Static specifier changed. ${oldExecutable.isStatic} -> ${newExecutable.isStatic}',
        changes,
        isCompatibleChange: false,
        changeCode: ApiChangeCode.ce14,
        isExperimental: isExperimental,
      );
      changes.addAll(
        _calculateEntryPointsDiff(
          oldExecutable.entryPoints,
          newExecutable.entryPoints,
          context,
          isExperimental: isExperimental,
        ),
      );

      return changes;
    });
  }

  /// returns a [Tuple2] containing
  /// - a [bool] indicating that the order between old and new changed amd
  /// - a [Map] between old parameters and new parameters that match
  Tuple2<
    bool,
    Map<ExecutableParameterDeclaration, ExecutableParameterDeclaration>
  >
  _findMatchesByName(
    List<ExecutableParameterDeclaration> oldParameters,
    List<ExecutableParameterDeclaration> newParameters,
  ) {
    bool reordered = false;
    final oldParametersWithoutNamed = oldParameters
        .where((oldParameter) => !oldParameter.isNamed)
        .toList();
    final newParametersWithoutNamed = newParameters
        .where((newParameter) => !newParameter.isNamed)
        .toList();

    final result =
        <ExecutableParameterDeclaration, ExecutableParameterDeclaration>{};

    for (final oldParameter in oldParameters) {
      for (final matchingNewParameter in newParameters.where(
        (newParameter) => newParameter.name == oldParameter.name,
      )) {
        // Only for positional arguments: check the order
        if (!oldParameter.isNamed &&
            !matchingNewParameter.isNamed &&
            oldParametersWithoutNamed.indexOf(oldParameter) !=
                newParametersWithoutNamed.indexOf(matchingNewParameter)) {
          reordered = true;
        }
        result[oldParameter] = matchingNewParameter;
      }
    }
    return Tuple2(reordered, result);
  }

  /// returns a [Map] between old parameters and new parameters that match
  Map<ExecutableParameterDeclaration, ExecutableParameterDeclaration>
  _findMatchesByTypeOrder(
    List<ExecutableParameterDeclaration> oldParameters,
    List<ExecutableParameterDeclaration> newParameters,
  ) {
    final result =
        <ExecutableParameterDeclaration, ExecutableParameterDeclaration>{};
    int length = min(oldParameters.length, newParameters.length);
    for (int i = 0; i < length; i++) {
      if (oldParameters[i].typeName != newParameters[i].typeName) {
        // if we find a mismatch, immediately stop as we might face a reordering (but doesn't have to be, could also be a type change)
        return result;
      }
      result[oldParameters[i]] = newParameters[i];
    }
    return result;
  }

  /// returns a [Tuple2] containing
  /// - a [bool] indicating that the order between old and new changed amd
  /// - a [Map] between old parameters and new parameters that match
  Tuple2<
    bool,
    Map<ExecutableParameterDeclaration, ExecutableParameterDeclaration>
  >
  _findMatchingParameters(
    List<ExecutableParameterDeclaration> oldParameters,
    List<ExecutableParameterDeclaration> newParameters,
  ) {
    final oldParametersCopy = [...oldParameters];
    final newParametersCopy = [...newParameters];
    // 1st, find matching names
    final matchedByNameTuple = _findMatchesByName(
      oldParametersCopy,
      newParametersCopy,
    );
    final reordered = matchedByNameTuple.item1;
    final matchedByName = matchedByNameTuple.item2;
    // 2. remove them from the list
    for (final matchedOldParameter in matchedByName.keys) {
      oldParametersCopy.remove(matchedOldParameter);
      newParametersCopy.remove(matchedByName[matchedOldParameter]!);
    }
    // 2. find matching types in order
    final matchedByTypeOrder = _findMatchesByTypeOrder(
      oldParametersCopy,
      newParametersCopy,
    );
    final result =
        <ExecutableParameterDeclaration, ExecutableParameterDeclaration>{};
    result.addAll(matchedByName);
    result.addAll(matchedByTypeOrder);
    return Tuple2(reordered, result);
  }

  List<ApiChange> _calculateParametersDiff(
    List<ExecutableParameterDeclaration> oldParameters,
    List<ExecutableParameterDeclaration> newParameters,
    Stack<Declaration> context, {
    required bool isOverridable,
    required Map<String, TypeIdentifier> introducedTypeParameters,
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    final parameterMatchesTuple = _findMatchingParameters(
      oldParameters,
      newParameters,
    );
    final parameterMatches = parameterMatchesTuple.item2;
    final reordered = parameterMatchesTuple.item1;

    final changes = <ApiChange>[];
    final oldParametersCopy = [...oldParameters];
    final newParametersCopy = [...newParameters];

    for (final matchingOldParam in parameterMatches.keys) {
      final matchingNewParam = parameterMatches[matchingOldParam]!;
      oldParametersCopy.remove(matchingOldParam);
      newParametersCopy.remove(matchingNewParam);
      changes.addAll(
        _calculateParameterDiff(
          matchingOldParam,
          matchingNewParam,
          context,
          isOverridable: isOverridable,
          introducedTypeParameters: introducedTypeParameters,
          isExperimental: matchingNewParam.isExperimental || isExperimental,
          typeHierarchy: typeHierarchy,
        ),
      );
    }

    // the remaining old parameters have most probably been removed and the remaining
    // new parameters have most probably been added as parameters with equal name
    // already got matched by [_findMatchingParameters]
    for (final removedParameter in oldParametersCopy) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ce01,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.remove,
          isExperimental: isExperimental,
          changeDescription: 'Parameter "${removedParameter.name}" removed',
        ),
      );
    }
    for (final addedParameter in newParametersCopy) {
      // existing overrides don't accept the new parameter
      final breaksOverrides = isOverridable && !addedParameter.isRequired;
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ce02,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: breaksOverrides || addedParameter.isRequired
              ? ApiChangeType.addBreaking
              : ApiChangeType.addCompatibleMinor,
          isExperimental: isExperimental,
          changeDescription:
              'Parameter "${addedParameter.name}" added${breaksOverrides ? ' (breaks overrides)' : ''}',
        ),
      );
    }

    if (reordered) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ce04,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.changeBreaking,
          isExperimental: isExperimental,
          changeDescription: 'Order of parameters changed',
        ),
      );
    }

    return changes;
  }

  List<ApiChange> _calculateParameterDiff(
    ExecutableParameterDeclaration oldParam,
    ExecutableParameterDeclaration newParam,
    Stack<Declaration> context, {
    required bool isOverridable,
    required Map<String, TypeIdentifier> introducedTypeParameters,
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    final changes = <ApiChange>[];
    _comparePropertiesAndAddChange(
      oldParam.name,
      newParam.name,
      context,
      newParam,
      'Name of parameter "${oldParam.name}" changed. ${oldParam.name} -> ${newParam.name}',
      changes,
      isCompatibleChange: !oldParam
          .isNamed, // as long as the parameter isn't named a name change is not breaking
      changeCode: ApiChangeCode.ce03,
      isExperimental: isExperimental,
    );
    _comparePropertiesAndAddChange(
      oldParam.isDeprecated,
      newParam.isDeprecated,
      context,
      newParam,
      'Deprecated Flag of parameter "${oldParam.name}" changed. ${oldParam.isDeprecated ? 'deprecated' : 'not deprecated'} -> ${newParam.isDeprecated ? 'deprecated' : 'not deprecated'}',
      changes,
      isCompatibleChange: true,
      changeCode: ApiChangeCode.ce06,
      isExperimental: isExperimental,
    );
    _comparePropertiesAndAddChange(
      oldParam.isExperimental,
      newParam.isExperimental,
      context,
      newParam,
      'Experimental Flag changed. ${oldParam.isExperimental} -> ${newParam.isExperimental}',
      changes,
      isCompatibleChange: !newParam
          .isExperimental, //this is only non-breaking if the experimental flag is removed
      changeCode: ApiChangeCode.ce16,
      isExperimental:
          false, //we don't pass the experimental flag here because this would cause in a non-breaking change when the flag is added
    );
    _comparePropertiesAndAddChange(
      oldParam.isNamed,
      newParam.isNamed,
      context,
      newParam,
      'Kind of parameter "${oldParam.name}" changed. ${oldParam.isNamed ? 'named' : 'not named'} -> ${newParam.isNamed ? 'named' : 'not named'}',
      changes,
      changeCode: ApiChangeCode.ce07,
      isExperimental: isExperimental,
    );
    _comparePropertiesAndAddChange(
      oldParam.isRequired,
      newParam.isRequired,
      context,
      newParam,
      'Requiredness of parameter "${oldParam.name}" changed. ${oldParam.isRequired ? 'required' : 'not required'} -> ${newParam.isRequired ? 'required' : 'not required'}',
      changes,
      // if we change from required to not required then this change is
      // compatible for callers, but breaks overrides
      isCompatibleChange: oldParam.isRequired && !isOverridable,
      changeCode: ApiChangeCode.ce05,
      isExperimental: isExperimental,
    );
    _compareParameterTypesAndAddChange(
      TypeIdentifier.fromNameAndLibraryPath(
        typeName: oldParam.typeName,
        libraryPath: oldParam.typeFullLibraryName,
      ),
      TypeIdentifier.fromNameAndLibraryPath(
        typeName: newParam.typeName,
        libraryPath: newParam.typeFullLibraryName,
      ),
      context,
      newParam,
      'Type of parameter "${oldParam.name}" changed. ${oldParam.typeName} -> ${newParam.typeName}',
      changes,
      changeCode: ApiChangeCode.ce08,
      isOverridable: isOverridable,
      introducedTypeParameters: introducedTypeParameters,
      isExperimental: isExperimental,
      typeHierarchy: typeHierarchy,
    );
    if (!oldParam.isRequired && !newParam.isRequired) {
      _comparePropertiesAndAddChange(
        oldParam.defaultValue,
        newParam.defaultValue,
        context,
        newParam,
        'Default value of parameter "${oldParam.name}" changed. ${_describeDefaultValue(oldParam.defaultValue)} -> ${_describeDefaultValue(newParam.defaultValue)}',
        changes,
        changeCode: ApiChangeCode.ce17,
        isExperimental: isExperimental,
        // callers still compile, only the behavior of omitting the parameter
        // changes
        isCompatibleChange: true,
      );
    }
    return changes;
  }

  List<ApiChange> _calculateEntryPointsDiff(
    Set<String>? oldEntryPoints,
    Set<String>? newEntryPoints,
    Stack<Declaration> context, {
    required bool isExperimental,
  }) {
    if (oldEntryPoints == null || newEntryPoints == null) {
      // either old or new entry points are not known => we can't compare them
      return [];
    }
    final changes = List<ApiChange>.empty(growable: true);
    final diffResult = _diffIterables(
      oldEntryPoints,
      newEntryPoints,
      (oldT, newT) => oldT == newT,
      doOrderBeforeComparing: true,
    );
    for (final newEntryPoint in diffResult.remainingNew) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.cp01,
          contextTrace: _contextTraceFromStack(context),
          affectedDeclaration: context.top(),
          changeDescription: 'New entry point: $newEntryPoint',
          type: ApiChangeType.addCompatibleMinor,
          isExperimental: isExperimental,
        ),
      );
    }
    for (final oldEntryPoint in diffResult.remainingOld) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.cp02,
          contextTrace: _contextTraceFromStack(context),
          affectedDeclaration: context.top(),
          changeDescription: 'Entry point removed: $oldEntryPoint',
          type: ApiChangeType.remove,
          isExperimental: isExperimental,
        ),
      );
    }
    return changes;
  }

  List<ApiChange> _calculateTypeParametersDiff(
    List<String> oldTypeParameterNames,
    List<String> newTypeParameterNames,
    Stack<Declaration> context, {
    List<TypeIdentifier?> oldTypeParameterBounds = const [],
    List<TypeIdentifier?> newTypeParameterBounds = const [],
    bool isOverridable = false,
    bool isExecutable = false,
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    // existing call sites of a non generic function can't pass type
    // arguments, so they get inferred for type parameters added to a function
    // that can't be overridden
    final isGenericFunctionIntroduced =
        isExecutable &&
        !isOverridable &&
        oldTypeParameterNames.isEmpty &&
        newTypeParameterNames.isNotEmpty;
    if (options.ignoreTypeParameterNameChanges) {
      // we only care for the number of type parameters
      if (oldTypeParameterNames.length != newTypeParameterNames.length) {
        return [
          ApiChange(
            changeCode: ApiChangeCode.ci06,
            contextTrace: _contextTraceFromStack(context),
            affectedDeclaration: context.top(),
            type: isGenericFunctionIntroduced
                ? ApiChangeType.addCompatibleMinor
                : oldTypeParameterNames.length < newTypeParameterNames.length
                ? ApiChangeType.addBreaking
                : ApiChangeType.remove,
            isExperimental: isExperimental,
            changeDescription:
                'Number of type parameters changed. Before: "${oldTypeParameterNames.join(', ')}" After: "${newTypeParameterNames.join(', ')}"',
          ),
        ];
      }
    } else {
      // we have an exact look at the type parameters and even only a name change leads to an API change
      final tpnListDiff = _diffIterables<String>(
        oldTypeParameterNames,
        newTypeParameterNames,
        (oldTpn, newTpn) => oldTpn == newTpn,
      );
      final changes = <ApiChange>[];
      for (final removedTypeParameter in tpnListDiff.remainingOld) {
        changes.add(
          ApiChange(
            changeCode: ApiChangeCode.ci08,
            affectedDeclaration: context.top(),
            contextTrace: _contextTraceFromStack(context),
            type: ApiChangeType.remove,
            isExperimental: isExperimental,
            changeDescription: 'Type Parameter "$removedTypeParameter" removed',
          ),
        );
      }
      for (final addedTypeParameter in tpnListDiff.remainingNew) {
        changes.add(
          ApiChange(
            changeCode: ApiChangeCode.ci07,
            affectedDeclaration: context.top(),
            contextTrace: _contextTraceFromStack(context),
            type: isGenericFunctionIntroduced
                ? ApiChangeType.addCompatibleMinor
                : ApiChangeType.addBreaking,
            isExperimental: isExperimental,
            changeDescription: 'Type Parameter "$addedTypeParameter" added',
          ),
        );
      }
      if (changes.isNotEmpty) {
        return changes;
      }
    }
    if (oldTypeParameterNames.length != newTypeParameterNames.length ||
        oldTypeParameterBounds.length != oldTypeParameterNames.length ||
        newTypeParameterBounds.length != newTypeParameterNames.length) {
      // bounds are only comparable if both sides know them
      return const [];
    }
    final changes = <ApiChange>[];
    for (var i = 0; i < oldTypeParameterNames.length; i++) {
      final oldBound = _normalizeBound(oldTypeParameterBounds[i]);
      final newBound = _normalizeBound(newTypeParameterBounds[i]);
      if (oldBound?.packageAndTypeName == newBound?.packageAndTypeName) {
        continue;
      }
      // a looser bound accepts all type arguments that were valid before
      final isLoosened =
          newBound == null ||
          (oldBound != null &&
              typeHierarchy.isCompatibleReplacement(
                oldTypeIdentifier: oldBound,
                newTypeIdentifier: newBound,
                isTypePassedIn: true,
              ));
      // overrides have to declare the same bounds as the overridden method
      final isBreaking = !isLoosened || isOverridable;
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ci18,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: isBreaking
              ? ApiChangeType.changeBreaking
              : ApiChangeType.changeCompatibleMinor,
          isExperimental: isExperimental,
          changeDescription:
              'Bound of type parameter "${newTypeParameterNames[i]}" changed. ${oldBound?.typeName ?? '<none>'} -> ${newBound?.typeName ?? '<none>'}',
        ),
      );
    }
    return changes;
  }

  /// treats bounds that accept every type like no bound
  static TypeIdentifier? _normalizeBound(TypeIdentifier? bound) {
    if (bound == null || bound.isDynamic || bound.typeName == 'Object?') {
      return null;
    }
    return bound;
  }

  List<ApiChange> _calculateSuperTypesDiff(
    Set<String> oldSuperTypes,
    Set<String> newSuperTypes,
    Stack<Declaration> context, {
    required bool isExperimental,
  }) {
    final stpnListDiff = _diffIterables<String>(
      oldSuperTypes,
      newSuperTypes,
      (oldStpn, newStpn) => oldStpn == newStpn,
    );
    final changes = <ApiChange>[];

    // Look for supertype changes (same base type, different parameters)
    final remainingOld = stpnListDiff.remainingOld.toList();
    final remainingNew = stpnListDiff.remainingNew.toList();
    final pairedChanges = <String, String>{};

    for (final oldType in [...remainingOld]) {
      for (final newType in [...remainingNew]) {
        if (_areRelatedGenericTypes(oldType, newType)) {
          // Found a pair - this is a supertype change, not remove+add
          pairedChanges[oldType] = newType;
          remainingOld.remove(oldType);
          remainingNew.remove(newType);
          break; // Move to next old type
        }
      }
    }

    // Report supertype changes
    for (final entry in pairedChanges.entries) {
      final oldType = entry.key;
      final newType = entry.value;
      changes.add(
        ApiChange(
          changeCode:
              ApiChangeCode.ci12, // New change code for supertype changes
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType
              .changeBreaking, // Supertype changes are typically breaking
          isExperimental: isExperimental,
          changeDescription: 'Super Type changed from "$oldType" to "$newType"',
        ),
      );
    }

    for (final removedSuperType in remainingOld) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ci05,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.remove,
          isExperimental: isExperimental,
          changeDescription: 'Super Type "$removedSuperType" removed',
        ),
      );
    }

    for (final addedSuperType in remainingNew) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ci04,
          affectedDeclaration: context.top(),
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.addCompatibleMinor,
          isExperimental: isExperimental,
          changeDescription: 'Super Type "$addedSuperType" added',
        ),
      );
    }
    return changes;
  }

  /// Checks if two type strings represent related generic types
  /// (same base type, potentially different type parameters)
  bool _areRelatedGenericTypes(String type1, String type2) {
    final baseType1 = _extractBaseTypeName(type1);
    final baseType2 = _extractBaseTypeName(type2);

    return baseType1 == baseType2;
  }

  /// Extracts the base type name from a potentially generic type
  /// e.g., `MyClass<int, String>` -> `MyClass`
  String _extractBaseTypeName(String typeName) {
    final genericStart = typeName.indexOf('<');
    if (genericStart == -1) {
      return typeName;
    }
    return typeName.substring(0, genericStart);
  }

  List<ApiChange> _calculateFieldsDiff(
    List<FieldDeclaration> oldFieldDeclarations,
    List<FieldDeclaration> newFieldDeclarations,
    Stack<Declaration> context, {
    _MemberRules memberRules = _MemberRules.callerOnly,
    required isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    final fieldsDiff = _diffIterables<FieldDeclaration>(
      oldFieldDeclarations,
      newFieldDeclarations,
      (oldField, newField) =>
          // for top level elements we have to consider the path as well as we might run into duplicate namings otherwise
          oldField.name == newField.name &&
          (context.isNotEmpty ||
              oldField.relativePath == newField.relativePath),
    );
    final changes = <ApiChange>[];
    for (final oldField in fieldsDiff.matches.keys) {
      final newField = fieldsDiff.matches[oldField]!;
      changes.addAll(
        _calculateFieldDiff(
          oldField,
          newField,
          context,
          memberRules: memberRules,
          isExperimental: newField.isExperimental || isExperimental,
          typeHierarchy: typeHierarchy,
        ),
      );
    }
    for (final removedField in fieldsDiff.remainingOld) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.cf01,
          affectedDeclaration: removedField,
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.remove,
          isExperimental: removedField.isExperimental || isExperimental,
          changeDescription: 'Field "${removedField.name}" removed',
        ),
      );
    }
    for (final addedField in fieldsDiff.remainingNew) {
      // const fields are always static (instance const fields don't compile)
      final isRequired =
          memberRules.isAddingInstanceMembersBreaking &&
          !addedField.isStatic &&
          !addedField.isConst;
      // a new enum value breaks exhaustive `switch`es over the enum
      final isEnumValue = addedField.isEnumValue;
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.cf02,
          affectedDeclaration: addedField,
          contextTrace: _contextTraceFromStack(context),
          type: isRequired || isEnumValue
              ? ApiChangeType.addBreaking
              : ApiChangeType.addCompatibleMinor,
          isExperimental: isExperimental,
          changeDescription: isEnumValue
              ? 'Enum value "${addedField.name}" added (breaks exhaustive switches)'
              : 'Field "${addedField.name}" added${isRequired ? ' (required)' : ''}',
        ),
      );
    }
    return changes;
  }

  List<ApiChange> _calculateFieldDiff(
    FieldDeclaration oldField,
    FieldDeclaration newField,
    Stack<Declaration> context, {
    _MemberRules memberRules = _MemberRules.callerOnly,
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    return _executeInContext(context, newField, (context) {
      final isInstanceMember = !oldField.isStatic && !newField.isStatic;
      final isOverridable =
          memberRules.canInstanceMembersBeOverridden && isInstanceMember;
      final isAddingAccessorBreaking =
          memberRules.isAddingInstanceMembersBreaking && isInstanceMember;
      final changes = <ApiChange>[];
      _comparePropertiesAndAddChange(
        oldField.isDeprecated,
        newField.isDeprecated,
        context,
        newField,
        'Deprecated Flag changed. ${oldField.isDeprecated} -> ${newField.isDeprecated}',
        changes,
        isCompatibleChange: true,
        changeCode: ApiChangeCode.cf03,
        isExperimental: isExperimental,
      );
      _comparePropertiesAndAddChange(
        oldField.isExperimental,
        newField.isExperimental,
        context,
        newField,
        'Experimental Flag changed. ${oldField.isExperimental} -> ${newField.isExperimental}',
        changes,
        isCompatibleChange: !newField
            .isExperimental, //this is only non-breaking if the experimental flag is removed
        changeCode: ApiChangeCode.cf06,
        isExperimental:
            false, //we don't pass the experimental flag here because this would cause in a non-breaking change when the flag is added
      );
      final oldTypeIdentifier = TypeIdentifier.fromNameAndLibraryPath(
        typeName: oldField.typeName,
        libraryPath: oldField.typeFullLibraryName,
      );
      final newTypeIdentifier = TypeIdentifier.fromNameAndLibraryPath(
        typeName: newField.typeName,
        libraryPath: newField.typeFullLibraryName,
      );
      _comparePropertiesAndAddChange(
        oldField.typeName,
        newField.typeName,
        context,
        newField,
        'Type of field changed. ${oldField.typeName} -> ${newField.typeName}',
        changes,
        changeCode: ApiChangeCode.cf04,
        isExperimental: isExperimental,
        // the getter returns the type, the setter takes it. Only the existing
        // accessors have to stay compatible. Accessors that can be
        // overridden can't change their type at all.
        isCompatibleChange:
            !isOverridable &&
            (!(oldField.isReadable && newField.isReadable) ||
                typeHierarchy.isCompatibleReplacement(
                  oldTypeIdentifier: oldTypeIdentifier,
                  newTypeIdentifier: newTypeIdentifier,
                  isTypePassedIn: false,
                )) &&
            (!(oldField.isWriteable && newField.isWriteable) ||
                typeHierarchy.isCompatibleReplacement(
                  oldTypeIdentifier: oldTypeIdentifier,
                  newTypeIdentifier: newTypeIdentifier,
                  isTypePassedIn: true,
                )),
      );
      _comparePropertiesAndAddChange(
        oldField.isStatic,
        newField.isStatic,
        context,
        newField,
        'Static specifier changed. ${oldField.isStatic} -> ${newField.isStatic}',
        changes,
        changeCode: ApiChangeCode.cf05,
        isExperimental: isExperimental,
      );
      changes.addAll(
        _calculateEntryPointsDiff(
          oldField.entryPoints,
          newField.entryPoints,
          context,
          isExperimental: isExperimental,
        ),
      );
      _comparePropertiesAndAddChange(
        oldField.isReadable,
        newField.isReadable,
        context,
        newField,
        'Readability changed. ${oldField.isReadable} -> ${newField.isReadable}',
        changes,
        changeCode: ApiChangeCode.cf07,
        isExperimental: isExperimental,
        // the change is compatible if the field gained readability and
        // external subtypes don't have to implement the new getter
        isCompatibleChange: newField.isReadable && !isAddingAccessorBreaking,
      );
      _comparePropertiesAndAddChange(
        oldField.isWriteable,
        newField.isWriteable,
        context,
        newField,
        'Writability changed. ${oldField.isWriteable} -> ${newField.isWriteable}',
        changes,
        changeCode: ApiChangeCode.cf08,
        isExperimental: isExperimental,
        // the change is compatible if the field gained writability and
        // external subtypes don't have to implement the new setter
        isCompatibleChange: newField.isWriteable && !isAddingAccessorBreaking,
      );
      if (oldField.isConst != newField.isConst) {
        // const fields can be used in const contexts (const expressions,
        // default values, annotations, switch cases), so only removing const
        // breaks callers
        _comparePropertiesAndAddChange(
          oldField.isConst,
          newField.isConst,
          context,
          newField,
          newField.isConst
              ? 'Field "${newField.name}" became const'
              : 'Const modifier of field "${newField.name}" removed',
          changes,
          changeCode: ApiChangeCode.cf10,
          isExperimental: isExperimental,
          isCompatibleChange: newField.isConst,
        );
      } else if (oldField.isConst) {
        _comparePropertiesAndAddChange(
          oldField.constantValue,
          newField.constantValue,
          context,
          newField,
          'Constant value of field "${newField.name}" changed. ${_describeConstantValue(oldField.constantValue)} -> ${_describeConstantValue(newField.constantValue)}',
          changes,
          changeCode: ApiChangeCode.cf09,
          isExperimental: isExperimental,
          // callers still compile, only the value they observe changes
          isCompatibleChange: true,
        );
      }

      return changes;
    });
  }

  List<ApiChange> _calculateTypeAliasesDiff(
    List<TypeAliasDeclaration> oldTypeAliases,
    List<TypeAliasDeclaration> newTypeAliases,
    Stack<Declaration> context, {
    required TypeHierarchy typeHierarchy,
    required _TypeAliasInterfaceSwaps swaps,
  }) {
    final changes = <ApiChange>[];
    final typeAliasesReplacingInterfaces = {
      for (final MapEntry(key: oldInterface, :value)
          in swaps.interfacesReplacedByTypeAliases.entries)
        value.typeAlias: (oldInterface, value.aliasedInterface),
    };
    final typeAliasListDiff = _diffIterables<TypeAliasDeclaration>(
      oldTypeAliases.where(
        (t) => !swaps.typeAliasesReplacedByInterfaces.containsKey(t),
      ),
      newTypeAliases.where(
        (t) => !typeAliasesReplacingInterfaces.containsKey(t),
      ),
      (oldTypeAlias, newTypeAlias) =>
          oldTypeAlias.name == newTypeAlias.name &&
          oldTypeAlias.relativePath == newTypeAlias.relativePath,
    );
    for (final MapEntry(key: oldTypeAlias, value: newTypeAlias)
        in typeAliasListDiff.matches.entries) {
      changes.addAll(
        _calculateTypeAliasDiff(
          oldTypeAlias,
          newTypeAlias,
          context,
          isExperimental: newTypeAlias.isExperimental,
          typeHierarchy: typeHierarchy,
        ),
      );
    }
    for (final removedTypeAlias in typeAliasListDiff.remainingOld) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ct01,
          affectedDeclaration: removedTypeAlias,
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.remove,
          isExperimental: removedTypeAlias.isExperimental,
          changeDescription: 'Type alias "${removedTypeAlias.name}" removed',
        ),
      );
    }
    for (final addedTypeAlias in typeAliasListDiff.remainingNew) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ct02,
          affectedDeclaration: addedTypeAlias,
          contextTrace: _contextTraceFromStack(context),
          type: ApiChangeType.addCompatibleMinor,
          isExperimental: false,
          changeDescription: 'Type alias "${addedTypeAlias.name}" added',
        ),
      );
    }
    // `class X` -> `typedef X = Y`: compatible if X now refers to an
    // interface (the interfaces get compared separately)
    for (final MapEntry(key: typeAlias, value: (oldInterface, aliased))
        in typeAliasesReplacingInterfaces.entries) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ct04,
          affectedDeclaration: typeAlias,
          contextTrace: _contextTraceFromStack(context),
          type: aliased != null
              ? ApiChangeType.changeCompatibleMinor
              : ApiChangeType.changeBreaking,
          isExperimental: oldInterface.isExperimental,
          changeDescription:
              'Interface "${oldInterface.name}" replaced by type alias "${typeAlias.name} = ${typeAlias.aliasedTypeName}"',
        ),
      );
    }
    // `typedef X = _Y` -> `class X`: compatible if the aliased type couldn't
    // be referred to by other means
    for (final MapEntry(key: typeAlias, :value)
        in swaps.typeAliasesReplacedByInterfaces.entries) {
      changes.add(
        ApiChange(
          changeCode: ApiChangeCode.ct04,
          affectedDeclaration: value.interface,
          contextTrace: _contextTraceFromStack(context),
          type: value.isCompatible
              ? ApiChangeType.changeCompatibleMinor
              : ApiChangeType.changeBreaking,
          isExperimental: typeAlias.isExperimental,
          changeDescription:
              'Type alias "${typeAlias.name} = ${typeAlias.aliasedTypeName}" replaced by interface "${value.interface.name}"',
        ),
      );
    }
    return changes;
  }

  List<ApiChange> _calculateTypeAliasDiff(
    TypeAliasDeclaration oldTypeAlias,
    TypeAliasDeclaration newTypeAlias,
    Stack<Declaration> context, {
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    return _executeInContext(context, newTypeAlias, (context) {
      final changes = <ApiChange>[
        ..._calculateTypeParametersDiff(
          oldTypeAlias.typeParameterNames,
          newTypeAlias.typeParameterNames,
          context,
          oldTypeParameterBounds: oldTypeAlias.typeParameterBounds,
          newTypeParameterBounds: newTypeAlias.typeParameterBounds,
          isExperimental: isExperimental,
          typeHierarchy: typeHierarchy,
        ),
        ..._calculateEntryPointsDiff(
          oldTypeAlias.entryPoints,
          newTypeAlias.entryPoints,
          context,
          isExperimental: isExperimental,
        ),
      ];
      // the aliased type can't be checked for a compatible API and
      // compatible subtype relationships, so every change is treated as
      // breaking
      _comparePropertiesAndAddChange(
        oldTypeAlias.aliasedTypeName,
        newTypeAlias.aliasedTypeName,
        context,
        newTypeAlias,
        'Aliased type changed. ${oldTypeAlias.aliasedTypeName} -> ${newTypeAlias.aliasedTypeName}',
        changes,
        changeCode: ApiChangeCode.ct03,
        isExperimental: isExperimental,
      );
      _comparePropertiesAndAddChange(
        oldTypeAlias.isDeprecated,
        newTypeAlias.isDeprecated,
        context,
        newTypeAlias,
        'Deprecated Flag changed. ${oldTypeAlias.isDeprecated} -> ${newTypeAlias.isDeprecated}',
        changes,
        isCompatibleChange: true,
        changeCode: ApiChangeCode.ct05,
        isExperimental: isExperimental,
      );
      _comparePropertiesAndAddChange(
        oldTypeAlias.isExperimental,
        newTypeAlias.isExperimental,
        context,
        newTypeAlias,
        'Experimental Flag changed. ${oldTypeAlias.isExperimental} -> ${newTypeAlias.isExperimental}',
        changes,
        //this is only non-breaking if the experimental flag is removed
        isCompatibleChange: !newTypeAlias.isExperimental,
        changeCode: ApiChangeCode.ct06,
        isExperimental: false,
      );
      return changes;
    });
  }

  List<ApiChange> _calculateIOSPlatformConstraintsDiff(
    IOSPlatformConstraints? oldConstraints,
    IOSPlatformConstraints? newConstraints, {
    required bool isExperimental,
  }) {
    if (oldConstraints == null && newConstraints == null) {
      return [];
    }
    if (oldConstraints == null) {
      return [
        ApiChange(
          changeCode: ApiChangeCode.cpi01,
          affectedDeclaration: null,
          contextTrace: [],
          type: ApiChangeType.addBreaking,
          isExperimental: isExperimental,
          changeDescription: 'iOS platform added',
        ),
      ];
    }
    if (newConstraints == null) {
      return [
        ApiChange(
          changeCode: ApiChangeCode.cpi02,
          affectedDeclaration: null,
          contextTrace: [],
          type: ApiChangeType.remove,
          isExperimental: isExperimental,
          changeDescription: 'iOS platform removed',
        ),
      ];
    }
    if (oldConstraints.minimumOsVersion != newConstraints.minimumOsVersion) {
      bool isBreaking = true;
      // lowering the minimum OS version is not breaking. The rest is
      if (oldConstraints.minimumOsVersion != null &&
          newConstraints.minimumOsVersion != null &&
          oldConstraints.minimumOsVersion! > newConstraints.minimumOsVersion!) {
        isBreaking = false;
      }
      return [
        ApiChange(
          changeCode: ApiChangeCode.cpi03,
          affectedDeclaration: null,
          contextTrace: [],
          type: isBreaking
              ? ApiChangeType.changeBreaking
              : ApiChangeType.changeCompatibleMinor,
          isExperimental: isExperimental,
          changeDescription:
              'iOS platform minimum version changed from ${oldConstraints.minimumOsVersion} to ${newConstraints.minimumOsVersion}',
        ),
      ];
    }
    return [];
  }

  List<ApiChange> _calculateAndroidPlatformConstraintsDiff(
    AndroidPlatformConstraints? oldConstraints,
    AndroidPlatformConstraints? newConstraints, {
    required bool isExperimental,
  }) {
    if (oldConstraints == null && newConstraints == null) {
      return [];
    }
    if (oldConstraints == null) {
      return [
        ApiChange(
          changeCode: ApiChangeCode.cpa01,
          affectedDeclaration: null,
          contextTrace: [],
          type: ApiChangeType.addBreaking,
          isExperimental: isExperimental,
          changeDescription: 'Android platform added',
        ),
      ];
    }
    if (newConstraints == null) {
      return [
        ApiChange(
          changeCode: ApiChangeCode.cpa02,
          affectedDeclaration: null,
          contextTrace: [],
          type: ApiChangeType.remove,
          isExperimental: isExperimental,
          changeDescription: 'Android platform removed',
        ),
      ];
    }

    addIfChanged(
      int? oldVal,
      int? newVal,
      String valName,
      List<ApiChange> changes, {
      required ApiChangeCode changeCodeAdd,
      required ApiChangeCode changeCodeRemove,
      required ApiChangeCode changeCodeChanged,
    }) {
      if (oldVal == newVal) {
        return;
      }
      if (oldVal == null) {
        changes.add(
          ApiChange(
            changeCode: changeCodeAdd,
            affectedDeclaration: null,
            contextTrace: [],
            type: ApiChangeType.addBreaking,
            isExperimental: isExperimental,
            changeDescription: 'Android platform $valName added',
          ),
        );
        return;
      }
      if (newVal == null) {
        changes.add(
          ApiChange(
            changeCode: changeCodeRemove,
            affectedDeclaration: null,
            contextTrace: [],
            type: ApiChangeType.remove,
            isExperimental: isExperimental,
            changeDescription: 'Android platform $valName removed',
          ),
        );
        return;
      }
      bool isBreaking = true;
      // lowering the value is not breaking, the rest is
      if (oldVal > newVal) {
        isBreaking = false;
      }
      changes.add(
        ApiChange(
          changeCode: changeCodeChanged,
          affectedDeclaration: null,
          contextTrace: [],
          type: isBreaking
              ? ApiChangeType.changeBreaking
              : ApiChangeType.changeCompatibleMinor,
          isExperimental: isExperimental,
          changeDescription:
              'Android platform $valName changed from $oldVal to $newVal',
        ),
      );
    }

    List<ApiChange> changes = [];

    addIfChanged(
      oldConstraints.minSdkVersion,
      newConstraints.minSdkVersion,
      'minSdkVersion',
      changes,
      changeCodeAdd: ApiChangeCode.cpa03,
      changeCodeRemove: ApiChangeCode.cpa04,
      changeCodeChanged: ApiChangeCode.cpa05,
    );
    addIfChanged(
      oldConstraints.targetSdkVersion,
      newConstraints.targetSdkVersion,
      'targetSdkVersion',
      changes,
      changeCodeAdd: ApiChangeCode.cpa06,
      changeCodeRemove: ApiChangeCode.cpa07,
      changeCodeChanged: ApiChangeCode.cpa08,
    );
    addIfChanged(
      oldConstraints.compileSdkVersion,
      newConstraints.compileSdkVersion,
      'compileSdkVersion',
      changes,
      changeCodeAdd: ApiChangeCode.cpa09,
      changeCodeRemove: ApiChangeCode.cpa10,
      changeCodeChanged: ApiChangeCode.cpa11,
    );

    return changes;
  }

  List<ApiChange> _calculateSdkDiff(
    PackageApi oldApi,
    PackageApi newApi, {
    required bool isExperimental,
    required bool doCheckSdkVersion,
  }) {
    final result = <ApiChange>[];
    if (oldApi.sdkType != newApi.sdkType) {
      result.add(
        ApiChange(
          changeCode: ApiChangeCode.csdk01,
          affectedDeclaration: null,
          contextTrace: [],
          type: ApiChangeType.changeBreaking,
          isExperimental: isExperimental,
          changeDescription:
              'SDK type changed from ${oldApi.sdkType} to ${newApi.sdkType}',
        ),
      );
    }
    if (doCheckSdkVersion) {
      // lowering the version is no problem => check if new version is higher
      if (oldApi.minSdkVersion < newApi.minSdkVersion) {
        // raising the lower bound is a new feature (minor). Crossing a major
        // version changes the default language version of the package, which
        // can change the semantics of its API. For Dart 3 this means that
        // classes can no longer be used as mixins (unless declared as
        // `mixin class`).
        final crossesMajorVersion =
            oldApi.minSdkVersion.major < newApi.minSdkVersion.major;
        final lostMixins = crossesMajorVersion
            ? _findClassesNoLongerUsableAsMixins(oldApi, newApi)
            : const <String>[];
        final isBreaking =
            lostMixins.isNotEmpty ||
            (crossesMajorVersion && newApi.minSdkVersion.major > 3);
        result.add(
          ApiChange(
            changeCode: ApiChangeCode.csdk02,
            affectedDeclaration: null,
            contextTrace: [],
            type: isBreaking
                ? ApiChangeType.changeBreaking
                : ApiChangeType.changeCompatibleMinor,
            isExperimental: isExperimental,
            changeDescription:
                'Minimum SDK version changed from ${oldApi.minSdkVersion} to ${newApi.minSdkVersion}'
                '${crossesMajorVersion ? ' (new major language version)' : ''}'
                '${lostMixins.isNotEmpty ? '. Classes that can no longer be used as mixins: ${lostMixins.join(', ')}' : ''}',
          ),
        );
      }
    }
    return result;
  }

  /// Before Dart 3 every class without declared constructors (that extends
  /// `Object`) can be used as a mixin. Returns the names of classes of the old
  /// API that might have been used as mixins but can't be mixed in in the new
  /// API (when switching from a pre Dart 3 language version to Dart 3).
  ///
  /// The model doesn't contain declared constructors and super classes, so
  /// classes whose only public constructor looks like the implicit default
  /// constructor are considered usable as mixins.
  List<String> _findClassesNoLongerUsableAsMixins(
    PackageApi oldApi,
    PackageApi newApi,
  ) {
    if (oldApi.minSdkVersion.major >= 3 || newApi.minSdkVersion.major < 3) {
      return const [];
    }
    bool mightBeMixin(InterfaceDeclaration interface) {
      if (interface.kind != InterfaceKind.classDeclaration ||
          interface.name.startsWith('_')) {
        return false;
      }
      final constructors = interface.executableDeclarations.where(
        (executable) => executable.type == ExecutableType.constructor,
      );
      return constructors.every(
        (constructor) =>
            (constructor.name == 'new' ||
                constructor.name.isEmpty ||
                constructor.name == interface.name) &&
            constructor.parameters.isEmpty &&
            !constructor.isConst,
      );
    }

    final result = <String>{};
    for (final oldInterface in oldApi.interfaceDeclarations.where(
      mightBeMixin,
    )) {
      final newInterfaces = newApi.interfaceDeclarations.where(
        (newInterface) => newInterface.name == oldInterface.name,
      );
      // removed classes are reported on their own
      if (newInterfaces.isNotEmpty &&
          newInterfaces.every((newInterface) => !newInterface.canBeMixedIn)) {
        result.add(oldInterface.name);
      }
    }
    return result.toList()..sort();
  }

  List<ApiChange> _calculatePackageDependenciesDiff(
    PackageApi oldApi,
    PackageApi newApi, {
    required bool isExperimental,
  }) {
    final result = <ApiChange>[];
    final oldDependencies = oldApi.packageDependencies;
    final newDependencies = newApi.packageDependencies;
    final oldDependenciesMap = Map.fromEntries(
      oldDependencies.map((d) => MapEntry(d.packageName, d)),
    );
    final newDependenciesMap = Map.fromEntries(
      newDependencies.map((d) => MapEntry(d.packageName, d)),
    );
    final allDependencies = oldDependenciesMap.keys.toSet()
      ..addAll(newDependenciesMap.keys);

    for (final dependencyName in allDependencies) {
      final oldDependency = oldDependenciesMap[dependencyName];
      final newDependency = newDependenciesMap[dependencyName];

      // a new dependency that is part of the public API adds features,
      // other dependencies are internal changes
      if (oldDependency == null) {
        result.add(
          ApiChange(
            changeCode: ApiChangeCode.cd01,
            affectedDeclaration: null,
            contextTrace: [],
            type: newDependency!.isReferencedInPublicApi
                ? ApiChangeType.addCompatibleMinor
                : ApiChangeType.addCompatiblePatch,
            isExperimental: isExperimental,
            changeDescription: 'Package dependency added: "$dependencyName"',
          ),
        );
        continue;
      }

      // dependency is removed => non-breaking change
      if (newDependency == null) {
        result.add(
          ApiChange(
            changeCode: ApiChangeCode.cd02,
            affectedDeclaration: null,
            contextTrace: [],
            type: ApiChangeType.changeCompatiblePatch,
            isExperimental: isExperimental,
            changeDescription: 'Package dependency removed: "$dependencyName"',
          ),
        );
        continue;
      }

      // dependency is present in old and new API => check version
      if (oldDependency.packageVersion != newDependency.packageVersion) {
        // only check the version if it is not null (which means the package to compare with has a path or git dependency instead)
        // this can happen if the API is checked on a version that will be tweaked before publishing (e.g. turn path dependencies into pub refs)
        if (oldDependency.packageVersion == null ||
            newDependency.packageVersion == null) {
          logWarning(
            'Package dependency "$dependencyName" has a git or path dependency in one of the APIs. Skipping version check.',
          );
          continue;
        }
        final oldVersion = VersionConstraint.parse(
          oldDependency.packageVersion!,
        );
        final newVersion = VersionConstraint.parse(
          newDependency.packageVersion!,
        );

        // a new major version of a dependency whose types are part of the
        // public API changes the public API. Updating dependencies that are
        // only used internally is a patch.
        final isNonBreakingVersionChange = oldVersion.allowsAny(newVersion);
        final isPartOfPublicApi =
            oldDependency.isReferencedInPublicApi ||
            newDependency.isReferencedInPublicApi;
        final isBreaking = !isNonBreakingVersionChange && isPartOfPublicApi;
        result.add(
          ApiChange(
            changeCode: ApiChangeCode.cd03,
            affectedDeclaration: null,
            contextTrace: [],
            type: isBreaking
                ? ApiChangeType.changeBreaking
                : ApiChangeType.changeCompatiblePatch,
            isExperimental: isExperimental,
            changeDescription:
                'Package dependency "$dependencyName" version changed from "${oldDependency.packageVersion}" to "${newDependency.packageVersion}"${isBreaking ? ' (dependency is part of the public API)' : ''}',
          ),
        );
      }
    }
    return result;
  }

  List<Declaration> _contextTraceFromStack(Stack<Declaration> stack) {
    final reverseBackup = Stack<Declaration>();
    final result = <Declaration>[];
    while (stack.isNotEmpty) {
      final contextEntry = stack.pop();
      reverseBackup.push(contextEntry);
      result.add(contextEntry);
    }
    while (reverseBackup.isNotEmpty) {
      stack.push(reverseBackup.pop());
    }
    return result;
  }

  T _executeInContext<T>(
    Stack<Declaration> context,
    Declaration newContext,
    T Function(Stack<Declaration> context) fun,
  ) {
    context.push(newContext);
    final result = fun(context);
    context.pop();
    return result;
  }

  void _compareParameterTypesAndAddChange(
    TypeIdentifier oldTypeidentifier,
    TypeIdentifier newTypeIdentifier,
    Stack<Declaration> context,
    Declaration affectedDeclaration,
    String changeDescription,
    List<ApiChange> changes, {
    required ApiChangeCode changeCode,
    required bool isOverridable,
    required Map<String, TypeIdentifier> introducedTypeParameters,
    required bool isExperimental,
    required TypeHierarchy typeHierarchy,
  }) {
    if (oldTypeidentifier.packageAndTypeName !=
        newTypeIdentifier.packageAndTypeName) {
      final resolvedNewTypeIdentifier = _resolveIntroducedTypeParameter(
        newTypeIdentifier,
        introducedTypeParameters,
      );
      final isCompatibleForCallers = typeHierarchy.isCompatibleReplacement(
        oldTypeIdentifier: oldTypeidentifier,
        newTypeIdentifier: resolvedNewTypeIdentifier,
        isTypePassedIn: true,
      );
      // overrides have to accept the same types, so only equivalent types
      // (like `dynamic` and `Object?`) are compatible for them
      final isEquivalent =
          isCompatibleForCallers &&
          typeHierarchy.isCompatibleReplacement(
            oldTypeIdentifier: resolvedNewTypeIdentifier,
            newTypeIdentifier: oldTypeidentifier,
            isTypePassedIn: true,
          );
      final isBreaking = isOverridable
          ? !isEquivalent
          : !isCompatibleForCallers;
      changes.add(
        ApiChange(
          changeCode: changeCode,
          affectedDeclaration: affectedDeclaration,
          contextTrace: _contextTraceFromStack(context),
          type: isBreaking
              ? ApiChangeType.changeBreaking
              : ApiChangeType.changeCompatibleMinor,
          changeDescription: changeDescription,
          isExperimental: isExperimental,
        ),
      );
    }
  }

  /// the bound of type parameters without an explicit bound
  static const _topType = TypeIdentifier(
    typeName: 'Object?',
    packageName: 'dart',
    packageRelativeLibraryPath: '',
  );

  /// replaces a type parameter that got introduced to a previously non
  /// generic function by its bound
  static TypeIdentifier _resolveIntroducedTypeParameter(
    TypeIdentifier type,
    Map<String, TypeIdentifier> introducedTypeParameters,
  ) {
    final bound = introducedTypeParameters[type.nonNullableTypeName];
    if (bound == null) {
      return type;
    }
    return type.isNullable ? bound.asNullable() : bound;
  }

  /// `api_summary` reports no default value both for parameters without a
  /// default (or a `null` default) and for defaults that reference
  /// non-public declarations.
  static String _describeDefaultValue(String? defaultValue) =>
      defaultValue ?? '<none or not representable>';

  /// A `const` field always has a value; `api_summary` only omits it if the
  /// value references non-public declarations.
  static String _describeConstantValue(String? constantValue) =>
      constantValue ?? '<not representable>';

  void _comparePropertiesAndAddChange<T>(
    T oldValue,
    T newValue,
    Stack<Declaration> context,
    Declaration affectedDeclaration,
    String changeDescription,
    List<ApiChange> changes, {
    bool isCompatibleChange = false,
    required ApiChangeCode changeCode,
    required bool isExperimental,
  }) {
    if (oldValue != newValue) {
      changes.add(
        ApiChange(
          changeCode: changeCode,
          affectedDeclaration: affectedDeclaration,
          contextTrace: _contextTraceFromStack(context),
          type: isCompatibleChange
              ? ApiChangeType.changeCompatibleMinor
              : ApiChangeType.changeBreaking,
          changeDescription: changeDescription,
          isExperimental: isExperimental,
        ),
      );
    }
  }

  _ListDiffResult<T> _diffIterables<T>(
    Iterable<T> oldList,
    Iterable<T> newList,
    bool Function(T oldT, T newT) isSameFun, {
    bool doOrderBeforeComparing = false,
  }) {
    final remainingOld = [...oldList];
    final remainingNew = [...newList];
    if (doOrderBeforeComparing) {
      remainingOld.sort();
      remainingNew.sort();
    }
    final matches = <T, T>{};

    for (final oldItem in oldList) {
      final sameMatches = newList.where(
        (newItem) => isSameFun(oldItem, newItem),
      );
      if (sameMatches.isNotEmpty) {
        final matchingNewItem = sameMatches.singleOrNull;

        if (matchingNewItem == null) {
          // If we encounter more than one element here then our whole algorithm crashes (multiple items treated as equal)
          throw ArgumentError(
            'Multiple new items found with the same '
            'structure as the old item $oldItem: $sameMatches',
          );
        }
        remainingOld.remove(oldItem);
        remainingNew.remove(matchingNewItem);

        matches[oldItem] = matchingNewItem;
      }
    }
    return _ListDiffResult(remainingOld, remainingNew, matches);
  }
}

/// describes how external code can use the instance members of an interface
class _MemberRules {
  /// whether adding an instance member breaks external subtypes (because
  /// they have to implement it)
  final bool isAddingInstanceMembersBreaking;

  /// whether external subtypes can override the instance members
  final bool canInstanceMembersBeOverridden;

  /// whether external code can call the constructors (`false` for private
  /// declarations that are not referred to by a public type alias)
  final bool canConstructorsBeCalled;

  const _MemberRules({
    required this.isAddingInstanceMembersBreaking,
    required this.canInstanceMembersBeOverridden,
    required this.canConstructorsBeCalled,
  });

  /// rules for members that are only called by external code
  static const callerOnly = _MemberRules(
    isAddingInstanceMembersBreaking: false,
    canInstanceMembersBeOverridden: false,
    canConstructorsBeCalled: true,
  );
}

/// interfaces that got replaced by type aliases (and vice versa)
class _TypeAliasInterfaceSwaps {
  /// old interfaces whose name is a type alias in the new API.
  /// [aliasedInterface] is the interface the type alias refers to (if known).
  final interfacesReplacedByTypeAliases =
      Map<
        InterfaceDeclaration,
        ({
          TypeAliasDeclaration typeAlias,
          InterfaceDeclaration? aliasedInterface,
        })
      >.identity();

  /// old type aliases whose name is an interface in the new API.
  /// [aliasedInterface] is the old interface the type alias referred to (if
  /// known and compatible).
  final typeAliasesReplacedByInterfaces =
      Map<
        TypeAliasDeclaration,
        ({
          InterfaceDeclaration interface,
          InterfaceDeclaration? aliasedInterface,
          bool isCompatible,
        })
      >.identity();
}

class _ListDiffResult<T> {
  final List<T> remainingOld;
  final List<T> remainingNew;
  final Map<T, T> matches;

  _ListDiffResult(this.remainingOld, this.remainingNew, this.matches);
}
