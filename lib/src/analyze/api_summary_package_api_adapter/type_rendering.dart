part of '../api_summary_package_api_adapter.dart';

String _renderType(api_summary.ApiType type) {
  return switch (type) {
    api_summary.ApiDynamicType() => 'dynamic',
    api_summary.ApiVoidType() => 'void',
    api_summary.ApiTypeParameterType(:final name, :final isNullable) =>
      isNullable ? '$name?' : name,
    api_summary.ApiInterfaceType(
      :final name,
      :final typeArguments,
      :final isNullable,
    ) =>
      '$name${typeArguments.isEmpty ? '' : '<${typeArguments.map(_renderType).join(', ')}>'}${isNullable ? '?' : ''}',
    api_summary.ApiRecordType(
      :final positionalFields,
      :final namedFields,
      :final isNullable,
    ) =>
      '(${[...positionalFields.map(_renderType), if (namedFields.isNotEmpty) '{${namedFields.map((field) => '${_renderType(field.type)} ${field.name}').join(', ')}}'].join(', ')})${isNullable ? '?' : ''}',
    api_summary.ApiFunctionType(
      :final returnType,
      :final typeParameters,
      :final parameters,
      :final isNullable,
    ) =>
      '${_renderType(returnType)} Function${_renderTypeParameters(typeParameters)}(${_renderParameters(parameters, includeNames: false)})${isNullable ? '?' : ''}',
  };
}

String _renderTypeParameters(Map<String, api_summary.ApiType?> typeParameters) {
  if (typeParameters.isEmpty) {
    return '';
  }
  final rendered = typeParameters.entries.map((entry) {
    final bound = entry.value;
    return bound == null
        ? entry.key
        : '${entry.key} extends ${_renderType(bound)}';
  });
  return '<${rendered.join(', ')}>';
}

String _renderParameters(
  List<api_summary.ApiParameter> parameters, {
  bool includeNames = true,
}) {
  final requiredPositional = <String>[];
  final optionalPositional = <String>[];
  final named = <String>[];
  for (final parameter in parameters) {
    final includeParameterName =
        (includeNames || parameter.isNamed) && parameter.name.isNotEmpty;
    final rendered = includeParameterName
        ? '${_renderType(parameter.type)} ${parameter.name}'
        : _renderType(parameter.type);
    if (parameter.isNamed) {
      named.add(parameter.isRequired ? 'required $rendered' : rendered);
    } else if (parameter.isOptionalPositional) {
      optionalPositional.add(rendered);
    } else {
      requiredPositional.add(rendered);
    }
  }
  final parts = <String>[...requiredPositional];
  if (optionalPositional.isNotEmpty) {
    parts.add('[${optionalPositional.join(', ')}]');
  }
  if (named.isNotEmpty) {
    parts.add('{${named.join(', ')}}');
  }
  return parts.join(', ');
}

String? _libraryUriFromType(api_summary.ApiType type) {
  switch (type) {
    case api_summary.ApiInterfaceType(:final libraryUri):
      return _normalizeLibraryUri(libraryUri);
    default:
      return null;
  }
}

const _enumSuperTypeNames = ['Enum', 'Object'];

const _alwaysNullableTypeNames = {'void', 'dynamic', 'Null'};

final _identifierPattern = RegExp(r'(?<![\w$])([A-Za-z_$][\w$]*)(\??)');

/// Replaces the type parameters named in [typeArguments] within the rendered
/// [typeName] of an inherited member with the types the subtype binds them to.
String _substituteTypeArguments(
  String typeName,
  Map<String, api_summary.ApiType> typeArguments,
) {
  if (typeArguments.isEmpty) {
    return typeName;
  }
  return typeName.replaceAllMapped(_identifierPattern, (match) {
    final typeArgument = typeArguments[match[1]];
    if (typeArgument == null) {
      return match[0]!;
    }
    final rendered = _renderType(typeArgument);
    // `E?` bound to a type that is already nullable gets no second `?`.
    return match[2]!.isEmpty ||
            rendered.endsWith('?') ||
            _alwaysNullableTypeNames.contains(rendered)
        ? rendered
        : '$rendered?';
  });
}

/// The library of [typeName] after [_substituteTypeArguments].
String? _substitutedLibraryUri(
  String typeName,
  String? libraryUri,
  Map<String, api_summary.ApiType> typeArguments,
) {
  final typeArgument = typeArguments[_stripTypeSuffixes(typeName)];
  return typeArgument == null ? libraryUri : _libraryUriFromType(typeArgument);
}

ExecutableDeclaration _substituteExecutableTypeArguments(
  ExecutableDeclaration declaration,
  Map<String, api_summary.ApiType> typeArguments,
) {
  // The executable's own type parameters shadow those of its declaration.
  final visibleTypeArguments = {
    for (final entry in typeArguments.entries)
      if (!declaration.typeParameterNames.contains(entry.key))
        entry.key: entry.value,
  };
  if (visibleTypeArguments.isEmpty) {
    return declaration;
  }
  // A type argument naming one of the executable's own type parameters can't
  // be told apart from that parameter once substituted.
  final ownTypeParameterNames = declaration.typeParameterNames.toSet();
  final isCaptured = visibleTypeArguments.values.any(
    (typeArgument) => _identifierPattern
        .allMatches(_renderType(typeArgument))
        .any((match) => ownTypeParameterNames.contains(match[1])),
  );
  if (isCaptured) {
    return declaration;
  }
  return declaration.copyWith(
    returnTypeName: _substituteTypeArguments(
      declaration.returnTypeName,
      visibleTypeArguments,
    ),
    returnTypeFullLibraryName: _substitutedLibraryUri(
      declaration.returnTypeName,
      declaration.returnTypeFullLibraryName,
      visibleTypeArguments,
    ),
    parameters: [
      for (final parameter in declaration.parameters)
        parameter.copyWith(
          typeName: _substituteTypeArguments(
            parameter.typeName,
            visibleTypeArguments,
          ),
          typeFullLibraryName: _substitutedLibraryUri(
            parameter.typeName,
            parameter.typeFullLibraryName,
            visibleTypeArguments,
          ),
        ),
    ],
  );
}

String _stripTypeSuffixes(String typeName) {
  var value = typeName.trim();
  if (value.endsWith('?')) {
    value = value.substring(0, value.length - 1);
  }
  final genericStart = value.indexOf('<');
  if (genericStart >= 0) {
    value = value.substring(0, genericStart);
  }
  return value;
}

String? _normalizeLibraryUri(String? libraryUri) {
  if (libraryUri == null || libraryUri.isEmpty) {
    return null;
  }
  final uri = Uri.tryParse(libraryUri);
  if (uri != null && uri.scheme == 'file') {
    return Uri.file(path.normalize(uri.toFilePath())).toString();
  }
  return libraryUri;
}
