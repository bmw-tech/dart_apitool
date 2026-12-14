// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'interface_declaration.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$InterfaceDeclaration {
  /// name of this interface
  String get name;

  /// whether this interface is deprecated
  bool get isDeprecated;

  /// whether this interface is experimental
  bool get isExperimental;

  /// determines if this declaration is sealed
  bool get isSealed;

  /// determines if this declaration is abstract
  bool get isAbstract;

  /// the kind of this declaration
  InterfaceKind get kind;

  /// whether this declaration has the `base` modifier
  bool get isBase;

  /// whether this declaration has the `interface` modifier
  bool get isInterface;

  /// whether this declaration has the `final` modifier
  bool get isFinal;

  /// whether this class declaration has the `mixin` modifier (`mixin class`)
  bool get isMixinClass;

  /// names of the public subtypes on the exhaustiveness frontier of a
  /// `sealed` declaration
  Set<String> get sealedSubtypeNames;

  /// whether a `sealed` declaration has subtypes that are not public
  bool get hasNonPublicSealedSubtypes;

  /// names of the superclass constraints (`on` clause) of a mixin
  Set<String> get superclassConstraintNames;

  /// name of the extended type (`on` clause) of an extension
  String? get extendedTypeName;

  /// full library name of the extended type of an extension
  String? get extendedTypeFullLibraryName;

  /// usages of this interface
  Set<TypeUsage> get typeUsages;

  /// list of type parameter names
  List<String> get typeParameterNames;

  /// bounds of the type parameters (same order as [typeParameterNames],
  /// `null` for unbounded type parameters).
  /// Empty if the bounds are not known.
  List<TypeIdentifier?> get typeParameterBounds;

  /// set of super type names
  Set<String> get superTypeNames;

  /// executables that belong to this interface
  List<ExecutableDeclaration> get executableDeclarations;

  /// fields that belong to this interface
  List<FieldDeclaration> get fieldDeclarations;

  /// entry points this interface is reachable through
  Set<String>? get entryPoints;

  /// the relative path of the library
  String get relativePath;

  /// Create a copy of InterfaceDeclaration
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $InterfaceDeclarationCopyWith<InterfaceDeclaration> get copyWith =>
      _$InterfaceDeclarationCopyWithImpl<InterfaceDeclaration>(
        this as InterfaceDeclaration,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is InterfaceDeclaration &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.isDeprecated, isDeprecated) ||
                other.isDeprecated == isDeprecated) &&
            (identical(other.isExperimental, isExperimental) ||
                other.isExperimental == isExperimental) &&
            (identical(other.isSealed, isSealed) ||
                other.isSealed == isSealed) &&
            (identical(other.isAbstract, isAbstract) ||
                other.isAbstract == isAbstract) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.isBase, isBase) || other.isBase == isBase) &&
            (identical(other.isInterface, isInterface) ||
                other.isInterface == isInterface) &&
            (identical(other.isFinal, isFinal) || other.isFinal == isFinal) &&
            (identical(other.isMixinClass, isMixinClass) ||
                other.isMixinClass == isMixinClass) &&
            const DeepCollectionEquality().equals(
              other.sealedSubtypeNames,
              sealedSubtypeNames,
            ) &&
            (identical(
                  other.hasNonPublicSealedSubtypes,
                  hasNonPublicSealedSubtypes,
                ) ||
                other.hasNonPublicSealedSubtypes ==
                    hasNonPublicSealedSubtypes) &&
            const DeepCollectionEquality().equals(
              other.superclassConstraintNames,
              superclassConstraintNames,
            ) &&
            (identical(other.extendedTypeName, extendedTypeName) ||
                other.extendedTypeName == extendedTypeName) &&
            (identical(
                  other.extendedTypeFullLibraryName,
                  extendedTypeFullLibraryName,
                ) ||
                other.extendedTypeFullLibraryName ==
                    extendedTypeFullLibraryName) &&
            const DeepCollectionEquality().equals(
              other.typeUsages,
              typeUsages,
            ) &&
            const DeepCollectionEquality().equals(
              other.typeParameterNames,
              typeParameterNames,
            ) &&
            const DeepCollectionEquality().equals(
              other.typeParameterBounds,
              typeParameterBounds,
            ) &&
            const DeepCollectionEquality().equals(
              other.superTypeNames,
              superTypeNames,
            ) &&
            const DeepCollectionEquality().equals(
              other.executableDeclarations,
              executableDeclarations,
            ) &&
            const DeepCollectionEquality().equals(
              other.fieldDeclarations,
              fieldDeclarations,
            ) &&
            const DeepCollectionEquality().equals(
              other.entryPoints,
              entryPoints,
            ) &&
            (identical(other.relativePath, relativePath) ||
                other.relativePath == relativePath));
  }

  @override
  int get hashCode => Object.hashAll([
        runtimeType,
        name,
        isDeprecated,
        isExperimental,
        isSealed,
        isAbstract,
        kind,
        isBase,
        isInterface,
        isFinal,
        isMixinClass,
        const DeepCollectionEquality().hash(sealedSubtypeNames),
        hasNonPublicSealedSubtypes,
        const DeepCollectionEquality().hash(superclassConstraintNames),
        extendedTypeName,
        extendedTypeFullLibraryName,
        const DeepCollectionEquality().hash(typeUsages),
        const DeepCollectionEquality().hash(typeParameterNames),
        const DeepCollectionEquality().hash(typeParameterBounds),
        const DeepCollectionEquality().hash(superTypeNames),
        const DeepCollectionEquality().hash(executableDeclarations),
        const DeepCollectionEquality().hash(fieldDeclarations),
        const DeepCollectionEquality().hash(entryPoints),
        relativePath,
      ]);

  @override
  String toString() {
    return 'InterfaceDeclaration(name: $name, isDeprecated: $isDeprecated, isExperimental: $isExperimental, isSealed: $isSealed, isAbstract: $isAbstract, kind: $kind, isBase: $isBase, isInterface: $isInterface, isFinal: $isFinal, isMixinClass: $isMixinClass, sealedSubtypeNames: $sealedSubtypeNames, hasNonPublicSealedSubtypes: $hasNonPublicSealedSubtypes, superclassConstraintNames: $superclassConstraintNames, extendedTypeName: $extendedTypeName, extendedTypeFullLibraryName: $extendedTypeFullLibraryName, typeUsages: $typeUsages, typeParameterNames: $typeParameterNames, typeParameterBounds: $typeParameterBounds, superTypeNames: $superTypeNames, executableDeclarations: $executableDeclarations, fieldDeclarations: $fieldDeclarations, entryPoints: $entryPoints, relativePath: $relativePath)';
  }
}

/// @nodoc
abstract mixin class $InterfaceDeclarationCopyWith<$Res> {
  factory $InterfaceDeclarationCopyWith(
    InterfaceDeclaration value,
    $Res Function(InterfaceDeclaration) _then,
  ) = _$InterfaceDeclarationCopyWithImpl;
  @useResult
  $Res call({
    String name,
    bool isDeprecated,
    bool isExperimental,
    bool isSealed,
    bool isAbstract,
    InterfaceKind kind,
    bool isBase,
    bool isInterface,
    bool isFinal,
    bool isMixinClass,
    Set<String> sealedSubtypeNames,
    bool hasNonPublicSealedSubtypes,
    Set<String> superclassConstraintNames,
    String? extendedTypeName,
    String? extendedTypeFullLibraryName,
    Set<TypeUsage> typeUsages,
    List<String> typeParameterNames,
    List<TypeIdentifier?> typeParameterBounds,
    Set<String> superTypeNames,
    List<ExecutableDeclaration> executableDeclarations,
    List<FieldDeclaration> fieldDeclarations,
    Set<String>? entryPoints,
    String relativePath,
  });
}

/// @nodoc
class _$InterfaceDeclarationCopyWithImpl<$Res>
    implements $InterfaceDeclarationCopyWith<$Res> {
  _$InterfaceDeclarationCopyWithImpl(this._self, this._then);

  final InterfaceDeclaration _self;
  final $Res Function(InterfaceDeclaration) _then;

  /// Create a copy of InterfaceDeclaration
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? name = null,
    Object? isDeprecated = null,
    Object? isExperimental = null,
    Object? isSealed = null,
    Object? isAbstract = null,
    Object? kind = null,
    Object? isBase = null,
    Object? isInterface = null,
    Object? isFinal = null,
    Object? isMixinClass = null,
    Object? sealedSubtypeNames = null,
    Object? hasNonPublicSealedSubtypes = null,
    Object? superclassConstraintNames = null,
    Object? extendedTypeName = freezed,
    Object? extendedTypeFullLibraryName = freezed,
    Object? typeUsages = null,
    Object? typeParameterNames = null,
    Object? typeParameterBounds = null,
    Object? superTypeNames = null,
    Object? executableDeclarations = null,
    Object? fieldDeclarations = null,
    Object? entryPoints = freezed,
    Object? relativePath = null,
  }) {
    return _then(
      _self.copyWith(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                as String,
        isDeprecated: null == isDeprecated
            ? _self.isDeprecated
            : isDeprecated // ignore: cast_nullable_to_non_nullable
                as bool,
        isExperimental: null == isExperimental
            ? _self.isExperimental
            : isExperimental // ignore: cast_nullable_to_non_nullable
                as bool,
        isSealed: null == isSealed
            ? _self.isSealed
            : isSealed // ignore: cast_nullable_to_non_nullable
                as bool,
        isAbstract: null == isAbstract
            ? _self.isAbstract
            : isAbstract // ignore: cast_nullable_to_non_nullable
                as bool,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                as InterfaceKind,
        isBase: null == isBase
            ? _self.isBase
            : isBase // ignore: cast_nullable_to_non_nullable
                as bool,
        isInterface: null == isInterface
            ? _self.isInterface
            : isInterface // ignore: cast_nullable_to_non_nullable
                as bool,
        isFinal: null == isFinal
            ? _self.isFinal
            : isFinal // ignore: cast_nullable_to_non_nullable
                as bool,
        isMixinClass: null == isMixinClass
            ? _self.isMixinClass
            : isMixinClass // ignore: cast_nullable_to_non_nullable
                as bool,
        sealedSubtypeNames: null == sealedSubtypeNames
            ? _self.sealedSubtypeNames
            : sealedSubtypeNames // ignore: cast_nullable_to_non_nullable
                as Set<String>,
        hasNonPublicSealedSubtypes: null == hasNonPublicSealedSubtypes
            ? _self.hasNonPublicSealedSubtypes
            : hasNonPublicSealedSubtypes // ignore: cast_nullable_to_non_nullable
                as bool,
        superclassConstraintNames: null == superclassConstraintNames
            ? _self.superclassConstraintNames
            : superclassConstraintNames // ignore: cast_nullable_to_non_nullable
                as Set<String>,
        extendedTypeName: freezed == extendedTypeName
            ? _self.extendedTypeName
            : extendedTypeName // ignore: cast_nullable_to_non_nullable
                as String?,
        extendedTypeFullLibraryName: freezed == extendedTypeFullLibraryName
            ? _self.extendedTypeFullLibraryName
            : extendedTypeFullLibraryName // ignore: cast_nullable_to_non_nullable
                as String?,
        typeUsages: null == typeUsages
            ? _self.typeUsages
            : typeUsages // ignore: cast_nullable_to_non_nullable
                as Set<TypeUsage>,
        typeParameterNames: null == typeParameterNames
            ? _self.typeParameterNames
            : typeParameterNames // ignore: cast_nullable_to_non_nullable
                as List<String>,
        typeParameterBounds: null == typeParameterBounds
            ? _self.typeParameterBounds
            : typeParameterBounds // ignore: cast_nullable_to_non_nullable
                as List<TypeIdentifier?>,
        superTypeNames: null == superTypeNames
            ? _self.superTypeNames
            : superTypeNames // ignore: cast_nullable_to_non_nullable
                as Set<String>,
        executableDeclarations: null == executableDeclarations
            ? _self.executableDeclarations
            : executableDeclarations // ignore: cast_nullable_to_non_nullable
                as List<ExecutableDeclaration>,
        fieldDeclarations: null == fieldDeclarations
            ? _self.fieldDeclarations
            : fieldDeclarations // ignore: cast_nullable_to_non_nullable
                as List<FieldDeclaration>,
        entryPoints: freezed == entryPoints
            ? _self.entryPoints
            : entryPoints // ignore: cast_nullable_to_non_nullable
                as Set<String>?,
        relativePath: null == relativePath
            ? _self.relativePath
            : relativePath // ignore: cast_nullable_to_non_nullable
                as String,
      ),
    );
  }
}

/// @nodoc

class _InterfaceDeclaration extends InterfaceDeclaration
    implements Declaration {
  const _InterfaceDeclaration({
    required this.name,
    required this.isDeprecated,
    required this.isExperimental,
    required this.isSealed,
    required this.isAbstract,
    this.kind = InterfaceKind.classDeclaration,
    this.isBase = false,
    this.isInterface = false,
    this.isFinal = false,
    this.isMixinClass = false,
    final Set<String> sealedSubtypeNames = const <String>{},
    this.hasNonPublicSealedSubtypes = false,
    final Set<String> superclassConstraintNames = const <String>{},
    this.extendedTypeName,
    this.extendedTypeFullLibraryName,
    required final Set<TypeUsage> typeUsages,
    required final List<String> typeParameterNames,
    final List<TypeIdentifier?> typeParameterBounds = const <TypeIdentifier?>[],
    required final Set<String> superTypeNames,
    required final List<ExecutableDeclaration> executableDeclarations,
    required final List<FieldDeclaration> fieldDeclarations,
    final Set<String>? entryPoints,
    required this.relativePath,
  })  : _sealedSubtypeNames = sealedSubtypeNames,
        _superclassConstraintNames = superclassConstraintNames,
        _typeUsages = typeUsages,
        _typeParameterNames = typeParameterNames,
        _typeParameterBounds = typeParameterBounds,
        _superTypeNames = superTypeNames,
        _executableDeclarations = executableDeclarations,
        _fieldDeclarations = fieldDeclarations,
        _entryPoints = entryPoints,
        super._();

  /// name of this interface
  @override
  final String name;

  /// whether this interface is deprecated
  @override
  final bool isDeprecated;

  /// whether this interface is experimental
  @override
  final bool isExperimental;

  /// determines if this declaration is sealed
  @override
  final bool isSealed;

  /// determines if this declaration is abstract
  @override
  final bool isAbstract;

  /// the kind of this declaration
  @override
  @JsonKey()
  final InterfaceKind kind;

  /// whether this declaration has the `base` modifier
  @override
  @JsonKey()
  final bool isBase;

  /// whether this declaration has the `interface` modifier
  @override
  @JsonKey()
  final bool isInterface;

  /// whether this declaration has the `final` modifier
  @override
  @JsonKey()
  final bool isFinal;

  /// whether this class declaration has the `mixin` modifier (`mixin class`)
  @override
  @JsonKey()
  final bool isMixinClass;

  /// names of the public subtypes on the exhaustiveness frontier of a
  /// `sealed` declaration
  final Set<String> _sealedSubtypeNames;

  /// names of the public subtypes on the exhaustiveness frontier of a
  /// `sealed` declaration
  @override
  @JsonKey()
  Set<String> get sealedSubtypeNames {
    if (_sealedSubtypeNames is EqualUnmodifiableSetView)
      return _sealedSubtypeNames;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableSetView(_sealedSubtypeNames);
  }

  /// whether a `sealed` declaration has subtypes that are not public
  @override
  @JsonKey()
  final bool hasNonPublicSealedSubtypes;

  /// names of the superclass constraints (`on` clause) of a mixin
  final Set<String> _superclassConstraintNames;

  /// names of the superclass constraints (`on` clause) of a mixin
  @override
  @JsonKey()
  Set<String> get superclassConstraintNames {
    if (_superclassConstraintNames is EqualUnmodifiableSetView)
      return _superclassConstraintNames;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableSetView(_superclassConstraintNames);
  }

  /// name of the extended type (`on` clause) of an extension
  @override
  final String? extendedTypeName;

  /// full library name of the extended type of an extension
  @override
  final String? extendedTypeFullLibraryName;

  /// usages of this interface
  final Set<TypeUsage> _typeUsages;

  /// usages of this interface
  @override
  Set<TypeUsage> get typeUsages {
    if (_typeUsages is EqualUnmodifiableSetView) return _typeUsages;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableSetView(_typeUsages);
  }

  /// list of type parameter names
  final List<String> _typeParameterNames;

  /// list of type parameter names
  @override
  List<String> get typeParameterNames {
    if (_typeParameterNames is EqualUnmodifiableListView)
      return _typeParameterNames;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_typeParameterNames);
  }

  /// bounds of the type parameters (same order as [typeParameterNames],
  /// `null` for unbounded type parameters).
  /// Empty if the bounds are not known.
  final List<TypeIdentifier?> _typeParameterBounds;

  /// bounds of the type parameters (same order as [typeParameterNames],
  /// `null` for unbounded type parameters).
  /// Empty if the bounds are not known.
  @override
  @JsonKey()
  List<TypeIdentifier?> get typeParameterBounds {
    if (_typeParameterBounds is EqualUnmodifiableListView)
      return _typeParameterBounds;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_typeParameterBounds);
  }

  /// set of super type names
  final Set<String> _superTypeNames;

  /// set of super type names
  @override
  Set<String> get superTypeNames {
    if (_superTypeNames is EqualUnmodifiableSetView) return _superTypeNames;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableSetView(_superTypeNames);
  }

  /// executables that belong to this interface
  final List<ExecutableDeclaration> _executableDeclarations;

  /// executables that belong to this interface
  @override
  List<ExecutableDeclaration> get executableDeclarations {
    if (_executableDeclarations is EqualUnmodifiableListView)
      return _executableDeclarations;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_executableDeclarations);
  }

  /// fields that belong to this interface
  final List<FieldDeclaration> _fieldDeclarations;

  /// fields that belong to this interface
  @override
  List<FieldDeclaration> get fieldDeclarations {
    if (_fieldDeclarations is EqualUnmodifiableListView)
      return _fieldDeclarations;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_fieldDeclarations);
  }

  /// entry points this interface is reachable through
  final Set<String>? _entryPoints;

  /// entry points this interface is reachable through
  @override
  Set<String>? get entryPoints {
    final value = _entryPoints;
    if (value == null) return null;
    if (_entryPoints is EqualUnmodifiableSetView) return _entryPoints;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableSetView(value);
  }

  /// the relative path of the library
  @override
  final String relativePath;

  /// Create a copy of InterfaceDeclaration
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$InterfaceDeclarationCopyWith<_InterfaceDeclaration> get copyWith =>
      __$InterfaceDeclarationCopyWithImpl<_InterfaceDeclaration>(
        this,
        _$identity,
      );

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _InterfaceDeclaration &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.isDeprecated, isDeprecated) ||
                other.isDeprecated == isDeprecated) &&
            (identical(other.isExperimental, isExperimental) ||
                other.isExperimental == isExperimental) &&
            (identical(other.isSealed, isSealed) ||
                other.isSealed == isSealed) &&
            (identical(other.isAbstract, isAbstract) ||
                other.isAbstract == isAbstract) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.isBase, isBase) || other.isBase == isBase) &&
            (identical(other.isInterface, isInterface) ||
                other.isInterface == isInterface) &&
            (identical(other.isFinal, isFinal) || other.isFinal == isFinal) &&
            (identical(other.isMixinClass, isMixinClass) ||
                other.isMixinClass == isMixinClass) &&
            const DeepCollectionEquality().equals(
              other._sealedSubtypeNames,
              _sealedSubtypeNames,
            ) &&
            (identical(
                  other.hasNonPublicSealedSubtypes,
                  hasNonPublicSealedSubtypes,
                ) ||
                other.hasNonPublicSealedSubtypes ==
                    hasNonPublicSealedSubtypes) &&
            const DeepCollectionEquality().equals(
              other._superclassConstraintNames,
              _superclassConstraintNames,
            ) &&
            (identical(other.extendedTypeName, extendedTypeName) ||
                other.extendedTypeName == extendedTypeName) &&
            (identical(
                  other.extendedTypeFullLibraryName,
                  extendedTypeFullLibraryName,
                ) ||
                other.extendedTypeFullLibraryName ==
                    extendedTypeFullLibraryName) &&
            const DeepCollectionEquality().equals(
              other._typeUsages,
              _typeUsages,
            ) &&
            const DeepCollectionEquality().equals(
              other._typeParameterNames,
              _typeParameterNames,
            ) &&
            const DeepCollectionEquality().equals(
              other._typeParameterBounds,
              _typeParameterBounds,
            ) &&
            const DeepCollectionEquality().equals(
              other._superTypeNames,
              _superTypeNames,
            ) &&
            const DeepCollectionEquality().equals(
              other._executableDeclarations,
              _executableDeclarations,
            ) &&
            const DeepCollectionEquality().equals(
              other._fieldDeclarations,
              _fieldDeclarations,
            ) &&
            const DeepCollectionEquality().equals(
              other._entryPoints,
              _entryPoints,
            ) &&
            (identical(other.relativePath, relativePath) ||
                other.relativePath == relativePath));
  }

  @override
  int get hashCode => Object.hashAll([
        runtimeType,
        name,
        isDeprecated,
        isExperimental,
        isSealed,
        isAbstract,
        kind,
        isBase,
        isInterface,
        isFinal,
        isMixinClass,
        const DeepCollectionEquality().hash(_sealedSubtypeNames),
        hasNonPublicSealedSubtypes,
        const DeepCollectionEquality().hash(_superclassConstraintNames),
        extendedTypeName,
        extendedTypeFullLibraryName,
        const DeepCollectionEquality().hash(_typeUsages),
        const DeepCollectionEquality().hash(_typeParameterNames),
        const DeepCollectionEquality().hash(_typeParameterBounds),
        const DeepCollectionEquality().hash(_superTypeNames),
        const DeepCollectionEquality().hash(_executableDeclarations),
        const DeepCollectionEquality().hash(_fieldDeclarations),
        const DeepCollectionEquality().hash(_entryPoints),
        relativePath,
      ]);

  @override
  String toString() {
    return 'InterfaceDeclaration(name: $name, isDeprecated: $isDeprecated, isExperimental: $isExperimental, isSealed: $isSealed, isAbstract: $isAbstract, kind: $kind, isBase: $isBase, isInterface: $isInterface, isFinal: $isFinal, isMixinClass: $isMixinClass, sealedSubtypeNames: $sealedSubtypeNames, hasNonPublicSealedSubtypes: $hasNonPublicSealedSubtypes, superclassConstraintNames: $superclassConstraintNames, extendedTypeName: $extendedTypeName, extendedTypeFullLibraryName: $extendedTypeFullLibraryName, typeUsages: $typeUsages, typeParameterNames: $typeParameterNames, typeParameterBounds: $typeParameterBounds, superTypeNames: $superTypeNames, executableDeclarations: $executableDeclarations, fieldDeclarations: $fieldDeclarations, entryPoints: $entryPoints, relativePath: $relativePath)';
  }
}

/// @nodoc
abstract mixin class _$InterfaceDeclarationCopyWith<$Res>
    implements $InterfaceDeclarationCopyWith<$Res> {
  factory _$InterfaceDeclarationCopyWith(
    _InterfaceDeclaration value,
    $Res Function(_InterfaceDeclaration) _then,
  ) = __$InterfaceDeclarationCopyWithImpl;
  @override
  @useResult
  $Res call({
    String name,
    bool isDeprecated,
    bool isExperimental,
    bool isSealed,
    bool isAbstract,
    InterfaceKind kind,
    bool isBase,
    bool isInterface,
    bool isFinal,
    bool isMixinClass,
    Set<String> sealedSubtypeNames,
    bool hasNonPublicSealedSubtypes,
    Set<String> superclassConstraintNames,
    String? extendedTypeName,
    String? extendedTypeFullLibraryName,
    Set<TypeUsage> typeUsages,
    List<String> typeParameterNames,
    List<TypeIdentifier?> typeParameterBounds,
    Set<String> superTypeNames,
    List<ExecutableDeclaration> executableDeclarations,
    List<FieldDeclaration> fieldDeclarations,
    Set<String>? entryPoints,
    String relativePath,
  });
}

/// @nodoc
class __$InterfaceDeclarationCopyWithImpl<$Res>
    implements _$InterfaceDeclarationCopyWith<$Res> {
  __$InterfaceDeclarationCopyWithImpl(this._self, this._then);

  final _InterfaceDeclaration _self;
  final $Res Function(_InterfaceDeclaration) _then;

  /// Create a copy of InterfaceDeclaration
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? name = null,
    Object? isDeprecated = null,
    Object? isExperimental = null,
    Object? isSealed = null,
    Object? isAbstract = null,
    Object? kind = null,
    Object? isBase = null,
    Object? isInterface = null,
    Object? isFinal = null,
    Object? isMixinClass = null,
    Object? sealedSubtypeNames = null,
    Object? hasNonPublicSealedSubtypes = null,
    Object? superclassConstraintNames = null,
    Object? extendedTypeName = freezed,
    Object? extendedTypeFullLibraryName = freezed,
    Object? typeUsages = null,
    Object? typeParameterNames = null,
    Object? typeParameterBounds = null,
    Object? superTypeNames = null,
    Object? executableDeclarations = null,
    Object? fieldDeclarations = null,
    Object? entryPoints = freezed,
    Object? relativePath = null,
  }) {
    return _then(
      _InterfaceDeclaration(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                as String,
        isDeprecated: null == isDeprecated
            ? _self.isDeprecated
            : isDeprecated // ignore: cast_nullable_to_non_nullable
                as bool,
        isExperimental: null == isExperimental
            ? _self.isExperimental
            : isExperimental // ignore: cast_nullable_to_non_nullable
                as bool,
        isSealed: null == isSealed
            ? _self.isSealed
            : isSealed // ignore: cast_nullable_to_non_nullable
                as bool,
        isAbstract: null == isAbstract
            ? _self.isAbstract
            : isAbstract // ignore: cast_nullable_to_non_nullable
                as bool,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                as InterfaceKind,
        isBase: null == isBase
            ? _self.isBase
            : isBase // ignore: cast_nullable_to_non_nullable
                as bool,
        isInterface: null == isInterface
            ? _self.isInterface
            : isInterface // ignore: cast_nullable_to_non_nullable
                as bool,
        isFinal: null == isFinal
            ? _self.isFinal
            : isFinal // ignore: cast_nullable_to_non_nullable
                as bool,
        isMixinClass: null == isMixinClass
            ? _self.isMixinClass
            : isMixinClass // ignore: cast_nullable_to_non_nullable
                as bool,
        sealedSubtypeNames: null == sealedSubtypeNames
            ? _self._sealedSubtypeNames
            : sealedSubtypeNames // ignore: cast_nullable_to_non_nullable
                as Set<String>,
        hasNonPublicSealedSubtypes: null == hasNonPublicSealedSubtypes
            ? _self.hasNonPublicSealedSubtypes
            : hasNonPublicSealedSubtypes // ignore: cast_nullable_to_non_nullable
                as bool,
        superclassConstraintNames: null == superclassConstraintNames
            ? _self._superclassConstraintNames
            : superclassConstraintNames // ignore: cast_nullable_to_non_nullable
                as Set<String>,
        extendedTypeName: freezed == extendedTypeName
            ? _self.extendedTypeName
            : extendedTypeName // ignore: cast_nullable_to_non_nullable
                as String?,
        extendedTypeFullLibraryName: freezed == extendedTypeFullLibraryName
            ? _self.extendedTypeFullLibraryName
            : extendedTypeFullLibraryName // ignore: cast_nullable_to_non_nullable
                as String?,
        typeUsages: null == typeUsages
            ? _self._typeUsages
            : typeUsages // ignore: cast_nullable_to_non_nullable
                as Set<TypeUsage>,
        typeParameterNames: null == typeParameterNames
            ? _self._typeParameterNames
            : typeParameterNames // ignore: cast_nullable_to_non_nullable
                as List<String>,
        typeParameterBounds: null == typeParameterBounds
            ? _self._typeParameterBounds
            : typeParameterBounds // ignore: cast_nullable_to_non_nullable
                as List<TypeIdentifier?>,
        superTypeNames: null == superTypeNames
            ? _self._superTypeNames
            : superTypeNames // ignore: cast_nullable_to_non_nullable
                as Set<String>,
        executableDeclarations: null == executableDeclarations
            ? _self._executableDeclarations
            : executableDeclarations // ignore: cast_nullable_to_non_nullable
                as List<ExecutableDeclaration>,
        fieldDeclarations: null == fieldDeclarations
            ? _self._fieldDeclarations
            : fieldDeclarations // ignore: cast_nullable_to_non_nullable
                as List<FieldDeclaration>,
        entryPoints: freezed == entryPoints
            ? _self._entryPoints
            : entryPoints // ignore: cast_nullable_to_non_nullable
                as Set<String>?,
        relativePath: null == relativePath
            ? _self.relativePath
            : relativePath // ignore: cast_nullable_to_non_nullable
                as String,
      ),
    );
  }
}

// dart format on
