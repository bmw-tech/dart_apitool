part of '../api_summary_package_api_adapter.dart';

/// The type arguments [type] binds to the [typeParameterNames] of the
/// declaration it refers to, e.g. `{'E': int}` for `Base<int>` and
/// `class Base<E>`.
Map<String, api_summary.ApiType> _typeArgumentsOf(
  api_summary.ApiType type,
  Iterable<String> typeParameterNames,
) {
  if (type case api_summary.ApiInterfaceType(
    :final typeArguments,
  ) when typeArguments.length == typeParameterNames.length) {
    return Map.fromIterables(typeParameterNames, typeArguments);
  }
  return const {};
}

/// Replaces the type parameters in [type] with the types [typeArguments]
/// binds them to.
api_summary.ApiType _substituteType(
  api_summary.ApiType type,
  Map<String, api_summary.ApiType> typeArguments,
) {
  if (typeArguments.isEmpty) {
    return type;
  }
  switch (type) {
    case api_summary.ApiDynamicType() || api_summary.ApiVoidType():
      return type;
    case api_summary.ApiTypeParameterType(:final name, :final isNullable):
      final typeArgument = typeArguments[name];
      if (typeArgument == null) {
        return type;
      }
      return isNullable ? _asNullable(typeArgument) : typeArgument;
    case api_summary.ApiInterfaceType():
      return api_summary.ApiInterfaceType(
        name: type.name,
        libraryUri: type.libraryUri,
        typeArguments: [
          for (final typeArgument in type.typeArguments)
            _substituteType(typeArgument, typeArguments),
        ],
        isNullable: type.isNullable,
      );
    case api_summary.ApiRecordType():
      return api_summary.ApiRecordType(
        positionalFields: [
          for (final field in type.positionalFields)
            _substituteType(field, typeArguments),
        ],
        namedFields: [
          for (final field in type.namedFields)
            api_summary.ApiRecordNamedField(
              name: field.name,
              type: _substituteType(field.type, typeArguments),
            ),
        ],
        isNullable: type.isNullable,
      );
    case api_summary.ApiFunctionType():
      final scope = _enterScope(type.typeParameters, typeArguments);
      return api_summary.ApiFunctionType(
        returnType: _substituteType(type.returnType, scope.typeArguments),
        typeParameters: scope.typeParameters,
        parameters: _substituteParameters(type.parameters, scope.typeArguments),
        isNullable: type.isNullable,
      );
  }
}

/// [executable] as a member of a type that binds the type parameters of the
/// declaring type to [typeArguments].
api_summary.ApiExecutable _substituteExecutable(
  api_summary.ApiExecutable executable,
  Map<String, api_summary.ApiType> typeArguments,
) {
  if (typeArguments.isEmpty) {
    return executable;
  }
  final scope = _enterScope(executable.typeParameters, typeArguments);
  return api_summary.ApiExecutable(
    name: executable.name,
    locationUri: executable.locationUri,
    status: executable.status,
    kind: executable.kind,
    typeParameters: scope.typeParameters,
    returnType: _substituteType(executable.returnType, scope.typeArguments),
    parameters: _substituteParameters(
      executable.parameters,
      scope.typeArguments,
    ),
    isStatic: executable.isStatic,
    isConst: executable.isConst,
    isEnumConstant: executable.isEnumConstant,
    constantValue: executable.constantValue,
    isDeprecated: executable.isDeprecated,
    facets: executable.facets,
  );
}

/// The [typeParameters] of a generic function or method and the
/// [typeArguments] that apply within it.
///
/// Its own type parameters shadow those of the enclosing declaration. One that
/// a type argument refers to is renamed, so that the type argument keeps
/// referring to the enclosing type parameter:
/// `class Relay<T> extends Transformer<T>` turns
/// `E convert<T>(E element, T other)` into
/// `T convert<T1>(T element, T1 other)`.
({
  Map<String, api_summary.ApiType?> typeParameters,
  Map<String, api_summary.ApiType> typeArguments,
})
_enterScope(
  Map<String, api_summary.ApiType?> typeParameters,
  Map<String, api_summary.ApiType> typeArguments,
) {
  final scopedTypeArguments = {
    for (final MapEntry(:key, :value) in typeArguments.entries)
      if (!typeParameters.containsKey(key)) key: value,
  };
  final referencedNames = {
    for (final typeArgument in scopedTypeArguments.values)
      ..._typeParameterNamesIn(typeArgument),
  };
  final renamed = <String, String>{};
  for (final name in typeParameters.keys.where(referencedNames.contains)) {
    var index = 1;
    while (typeParameters.containsKey('$name$index') ||
        referencedNames.contains('$name$index')) {
      index++;
    }
    renamed[name] = '$name$index';
    scopedTypeArguments[name] = api_summary.ApiTypeParameterType(
      name: '$name$index',
      isNullable: false,
    );
  }
  return (
    typeParameters: {
      for (final MapEntry(:key, :value) in typeParameters.entries)
        renamed[key] ?? key: value == null
            ? null
            : _substituteType(value, scopedTypeArguments),
    },
    typeArguments: scopedTypeArguments,
  );
}

/// The names of the type parameters [type] refers to.
Iterable<String> _typeParameterNamesIn(api_summary.ApiType type) sync* {
  switch (type) {
    case api_summary.ApiDynamicType() || api_summary.ApiVoidType():
      break;
    case api_summary.ApiTypeParameterType(:final name):
      yield name;
    case api_summary.ApiInterfaceType(:final typeArguments):
      for (final typeArgument in typeArguments) {
        yield* _typeParameterNamesIn(typeArgument);
      }
    case api_summary.ApiRecordType(:final positionalFields, :final namedFields):
      for (final field in positionalFields) {
        yield* _typeParameterNamesIn(field);
      }
      for (final field in namedFields) {
        yield* _typeParameterNamesIn(field.type);
      }
    case api_summary.ApiFunctionType(
      :final returnType,
      :final typeParameters,
      :final parameters,
    ):
      for (final nestedType in [
        returnType,
        ...typeParameters.values.whereType<api_summary.ApiType>(),
        ...parameters.map((parameter) => parameter.type),
      ]) {
        yield* _typeParameterNamesIn(
          nestedType,
        ).where((name) => !typeParameters.containsKey(name));
      }
  }
}

List<api_summary.ApiParameter> _substituteParameters(
  List<api_summary.ApiParameter> parameters,
  Map<String, api_summary.ApiType> typeArguments,
) {
  return [
    for (final parameter in parameters)
      api_summary.ApiParameter(
        name: parameter.name,
        type: _substituteType(parameter.type, typeArguments),
        isRequired: parameter.isRequired,
        isNamed: parameter.isNamed,
        isOptionalPositional: parameter.isOptionalPositional,
        isDeprecated: parameter.isDeprecated,
        defaultValue: parameter.defaultValue,
      ),
  ];
}

/// [type] as the type `T?` with `T` bound to [type].
api_summary.ApiType _asNullable(api_summary.ApiType type) {
  return switch (type) {
    // `dynamic`, `void` and `Null` already contain `null`.
    api_summary.ApiDynamicType() || api_summary.ApiVoidType() => type,
    api_summary.ApiInterfaceType(name: 'Null', libraryUri: 'dart:core') => type,
    api_summary.ApiTypeParameterType(:final name) =>
      api_summary.ApiTypeParameterType(name: name, isNullable: true),
    api_summary.ApiInterfaceType() => api_summary.ApiInterfaceType(
      name: type.name,
      libraryUri: type.libraryUri,
      typeArguments: type.typeArguments,
      isNullable: true,
    ),
    api_summary.ApiRecordType() => api_summary.ApiRecordType(
      positionalFields: type.positionalFields,
      namedFields: type.namedFields,
      isNullable: true,
    ),
    api_summary.ApiFunctionType() => api_summary.ApiFunctionType(
      returnType: type.returnType,
      typeParameters: type.typeParameters,
      parameters: type.parameters,
      isNullable: true,
    ),
  };
}
