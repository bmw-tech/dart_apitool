import 'package:freezed_annotation/freezed_annotation.dart';

import 'declaration.dart';

part 'field_declaration.freezed.dart';

/// represents a found FieldDeclaration
@freezed
sealed class FieldDeclaration with _$FieldDeclaration implements Declaration {
  const FieldDeclaration._();

  /// the signature of this field declaration.
  ///
  /// Contains the type (including type parameters and nullability) as well as the name of this field
  String get signature => _computeSignature();

  @Implements<Declaration>()
  const factory FieldDeclaration({
    /// type of this field
    required String typeName,

    /// full library name for the type
    required String? typeFullLibraryName,

    /// name of this field
    required String name,

    /// whether this field is deprecated
    required bool isDeprecated,

    /// whether this field is static
    required bool isStatic,

    /// whether this field is a constant
    required bool isConst,

    /// whether this field is a value of an enum
    @Default(false) bool isEnumValue,

    /// whether this field is experimental
    required bool isExperimental,

    /// entry points this field is reachable through
    Set<String>? entryPoints,

    /// the relative path of the library
    required String relativePath,

    /// whether this field is readable
    required bool isReadable,

    /// whether this field is writeable
    required bool isWriteable,

    /// canonical string representation of the constant value, if this is a const field
    String? constantValue,
  }) = _FieldDeclaration;

  /// helper to compute the signature of a field
  String _computeSignature() {
    return '$typeName $name';
  }
}
