import 'package:freezed_annotation/freezed_annotation.dart';

import '../utils/string_utils.dart';
import 'declaration.dart';
import 'executable_declaration.dart';
import 'field_declaration.dart';
import 'type_hierarchy.dart';
import 'type_usage.dart';
import 'type_usage_kind.dart';

part 'interface_declaration.freezed.dart';

/// the kind of declaration an [InterfaceDeclaration] represents
enum InterfaceKind {
  /// a `class` declaration (including `mixin class`)
  classDeclaration,

  /// a `mixin` declaration
  mixinDeclaration,

  /// an `enum` declaration
  enumDeclaration,

  /// an `extension` declaration
  extension,

  /// an `extension type` declaration
  extensionType,
}

/// Represents a found interface declaration
@freezed
sealed class InterfaceDeclaration
    with _$InterfaceDeclaration
    implements Declaration {
  /// the signature of this interface condensed to one String
  /// contains Type arguments as well as base types or implemented interfaces
  String get signature => _computeSignature();

  const InterfaceDeclaration._();

  @Implements<Declaration>()
  const factory InterfaceDeclaration({
    /// name of this interface
    required String name,

    /// whether this interface is deprecated
    required bool isDeprecated,

    /// whether this interface is experimental
    required bool isExperimental,

    /// determines if this declaration is sealed
    required bool isSealed,

    /// determines if this declaration is abstract
    required bool isAbstract,

    /// the kind of this declaration
    @Default(InterfaceKind.classDeclaration) InterfaceKind kind,

    /// whether this declaration has the `base` modifier
    @Default(false) bool isBase,

    /// whether this declaration has the `interface` modifier
    @Default(false) bool isInterface,

    /// whether this declaration has the `final` modifier
    @Default(false) bool isFinal,

    /// whether this class declaration has the `mixin` modifier (`mixin class`)
    @Default(false) bool isMixinClass,

    /// names of the public subtypes on the exhaustiveness frontier of a
    /// `sealed` declaration
    @Default(<String>{}) Set<String> sealedSubtypeNames,

    /// whether a `sealed` declaration has subtypes that are not public
    @Default(false) bool hasNonPublicSealedSubtypes,

    /// names of the superclass constraints (`on` clause) of a mixin
    @Default(<String>{}) Set<String> superclassConstraintNames,

    /// name of the extended type (`on` clause) of an extension
    String? extendedTypeName,

    /// full library name of the extended type of an extension
    String? extendedTypeFullLibraryName,

    /// usages of this interface
    required Set<TypeUsage> typeUsages,

    /// list of type parameter names
    required List<String> typeParameterNames,

    /// bounds of the type parameters (same order as [typeParameterNames],
    /// `null` for unbounded type parameters).
    /// Empty if the bounds are not known.
    @Default(<TypeIdentifier?>[]) List<TypeIdentifier?> typeParameterBounds,

    /// set of super type names
    required Set<String> superTypeNames,

    /// executables that belong to this interface
    required List<ExecutableDeclaration> executableDeclarations,

    /// fields that belong to this interface
    required List<FieldDeclaration> fieldDeclarations,

    /// entry points this interface is reachable through
    Set<String>? entryPoints,

    /// the relative path of the library
    required String relativePath,
  }) = _InterfaceDeclaration;

  String _computeSignature() {
    String superTypeSuffix = '';
    if (superTypeNames.isNotEmpty) {
      superTypeSuffix = ' : ${superTypeNames.join(', ')}';
    }
    final typeParameterSuffix = getTypeParameterSuffix(typeParameterNames);
    return '$name$typeParameterSuffix$superTypeSuffix';
  }

  /// determines if this interface is required (meaning: can be used in a type hierarchy by the consumer)
  bool get isRequired =>
      isAbstract &&
      !isSealed &&
      typeUsages.any((tu) => tu.kind == TypeUsageKind.input);

  /// whether other libraries can implement this declaration
  /// (`implements X`).
  ///
  /// This only looks at the declaration itself. For `sealed` declarations the
  /// public subtypes have to be taken into account as well.
  bool get canBeImplemented => switch (kind) {
    InterfaceKind.classDeclaration => !isSealed && !isFinal && !isBase,
    InterfaceKind.mixinDeclaration => !isBase,
    _ => false,
  };

  /// whether other libraries can extend this declaration (`extends X`)
  bool get canBeExtended => switch (kind) {
    InterfaceKind.classDeclaration => !isSealed && !isFinal && !isInterface,
    _ => false,
  };

  /// whether other libraries can mix in this declaration (`with X`)
  bool get canBeMixedIn => switch (kind) {
    InterfaceKind.classDeclaration => isMixinClass,
    InterfaceKind.mixinDeclaration => true,
    _ => false,
  };

  /// the modifiers and the kind of this declaration as written in Dart
  /// (e.g. `abstract base class`)
  String get modifierDescription {
    return [
      if (isSealed) 'sealed',
      if (isAbstract) 'abstract',
      if (isBase) 'base',
      if (isInterface) 'interface',
      if (isFinal) 'final',
      if (isMixinClass) 'mixin',
      switch (kind) {
        InterfaceKind.classDeclaration => 'class',
        InterfaceKind.mixinDeclaration => 'mixin',
        InterfaceKind.enumDeclaration => 'enum',
        InterfaceKind.extension => 'extension',
        InterfaceKind.extensionType => 'extension type',
      },
    ].join(' ');
  }
}
