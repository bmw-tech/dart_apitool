import 'package:freezed_annotation/freezed_annotation.dart';

import 'declaration.dart';
import 'type_hierarchy.dart';

part 'type_alias_declaration.freezed.dart';

/// represents a found TypeAliasDeclaration
@freezed
sealed class TypeAliasDeclaration
    with _$TypeAliasDeclaration
    implements Declaration {
  const TypeAliasDeclaration._();

  /// the signature of this type alias declaration.
  ///
  /// Contains the type (including type parameters and nullability) as well as the name of this field
  String get signature => _computeSignature();

  @Implements<Declaration>()
  const factory TypeAliasDeclaration({
    /// name of this type alias
    required String name,

    /// name of the aliased type
    required String aliasedTypeName,

    /// full library name of the aliased type
    String? aliasedTypeFullLibraryName,

    /// whether the aliased type is a function type
    @Default(false) bool isFunctionTypeAlias,

    /// list of type parameter names
    @Default(<String>[]) List<String> typeParameterNames,

    /// bounds of the type parameters (same order as [typeParameterNames],
    /// `null` for unbounded type parameters).
    /// Empty if the bounds are not known.
    @Default(<TypeIdentifier?>[]) List<TypeIdentifier?> typeParameterBounds,

    /// whether this type alias is deprecated
    required bool isDeprecated,

    /// whether this type alias is experimental
    required bool isExperimental,

    /// entry points this type alias is reachable through
    Set<String>? entryPoints,

    /// the relative path of the library
    required String relativePath,
  }) = _TypeAliasDeclaration;

  /// helper to compute the signature of a field
  String _computeSignature() {
    return '$name = $aliasedTypeName';
  }
}
