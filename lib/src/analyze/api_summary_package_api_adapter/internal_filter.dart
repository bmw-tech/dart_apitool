part of '../api_summary_package_api_adapter.dart';

/// The declaration kinds of an [api_summary.ApiLibrary] in its JSON form.
const _declarationListKeys = [
  'classes',
  'enums',
  'mixins',
  'extensions',
  'extensionTypes',
  'functions',
  'typeAliases',
];

/// The member lists of a declaration in its JSON form.
const _memberListKeys = ['constructors', 'methods'];

/// Removes `@internal` declarations and members from [summary].
///
/// Members annotated with `@internal` are removed from declarations (except
/// constructors and synthetic enum `values` getters on `@internal` types, where
/// `api_summary` copies the type's `@internal` facet onto synthetic members).
/// Declarations that are `@internal` (directly or via an `@internal` library)
/// or non-public are kept only as long as the remaining API still refers to
/// them, e.g. an `@internal` class returned by a public function.
@visibleForTesting
api_summary.ApiSummary filterInternalDeclarations(
  api_summary.ApiSummary summary, {
  required String packageName,
  required String packagePath,
}) {
  final json = summary.toJson();
  final libraries = (json['libraries'] as List).cast<Map<String, dynamic>>();
  final normalizedLibPath = path.normalize(path.absolute(packagePath, 'lib'));

  String normalizeUri(String uri) => _canonicalLibraryUri(
    uri,
    packageName: packageName,
    normalizedLibPath: normalizedLibPath,
  );

  var removedMembers = false;
  var hasCandidates = false;
  // Named declarations that may only be part of the API if they are referenced.
  final candidates = <(String, String), Map<String, dynamic>>{};
  final roots = <Map<String, dynamic>>[];

  for (final library in libraries) {
    final libraryUri = library['uri'] as String;
    final libraryIsInternal = _hasInternalFacet(library);
    for (final key in _declarationListKeys) {
      for (final declaration in _jsonList(library[key])) {
        final status = declaration['status'];
        if (status == api_summary.ApiDeclarationStatus.referenced.name) {
          continue;
        }
        final declarationIsInternal = _hasInternalFacet(declaration);
        for (final memberKey in _memberListKeys) {
          if (declarationIsInternal && memberKey == 'constructors') {
            continue;
          }
          final members = _jsonList(declaration[memberKey]);
          final keepEnumValues = declarationIsInternal && key == 'enums';
          bool shouldRemove(Map<String, dynamic> member) =>
              _hasInternalFacet(member) &&
              !(keepEnumValues && _isSyntheticEnumValues(member));
          if (members.any(shouldRemove)) {
            removedMembers = true;
            declaration[memberKey] = members
                .where((member) => !shouldRemove(member))
                .toList();
          }
        }
        if (libraryIsInternal ||
            declarationIsInternal ||
            status == api_summary.ApiDeclarationStatus.nonPublic.name) {
          hasCandidates = true;
          final name = declaration['name'] as String;
          if (name.isNotEmpty) {
            candidates[_declarationId(declaration, libraryUri, normalizeUri)] =
                declaration;
          }
        } else {
          roots.add(declaration);
        }
      }
    }
  }
  if (!hasCandidates && !removedMembers) {
    return summary;
  }

  final kept = <(String, String)>{};
  final pending = [...roots];
  while (pending.isNotEmpty) {
    for (final reference in _referencedDeclarations(
      pending.removeLast(),
      normalizeUri,
    )) {
      final candidate = candidates[reference];
      if (candidate != null && kept.add(reference)) {
        pending.add(candidate);
      }
    }
  }

  for (final library in libraries) {
    final libraryUri = library['uri'] as String;
    final libraryIsInternal = _hasInternalFacet(library);
    for (final key in _declarationListKeys) {
      final declarations = _jsonList(library[key]);
      if (declarations.isEmpty) continue;
      library[key] = declarations.where((declaration) {
        final status = declaration['status'];
        if (status == api_summary.ApiDeclarationStatus.referenced.name) {
          return true;
        }
        final isCandidate =
            libraryIsInternal ||
            _hasInternalFacet(declaration) ||
            status == api_summary.ApiDeclarationStatus.nonPublic.name;
        if (!isCandidate) {
          return true;
        }
        final name = declaration['name'] as String;
        if (name.isEmpty) {
          return false;
        }
        return kept.contains(
          _declarationId(declaration, libraryUri, normalizeUri),
        );
      }).toList();
    }
  }
  return api_summary.ApiSummary.fromJson(json);
}

List<Map<String, dynamic>> _jsonList(Object? value) =>
    (value as List?)?.cast<Map<String, dynamic>>() ?? const [];

bool _isSyntheticEnumValues(Map<String, dynamic> member) =>
    member['name'] == 'values' &&
    member['kind'] == api_summary.ApiExecutableKind.getter.name &&
    member['isStatic'] == true;

bool _hasInternalFacet(Map<String, dynamic> node) =>
    _jsonList(node['facets']).any(
      (facet) =>
          (facet['contracts'] as List?)?.contains(
            api_summary.MetaContract.internal.name,
          ) ??
          false,
    );

(String, String) _declarationId(
  Map<String, dynamic> declaration,
  String libraryUri,
  String Function(String) normalizeUri,
) => (
  declaration['name'] as String,
  normalizeUri(declaration['locationUri'] as String? ?? libraryUri),
);

/// Normalizes [libraryUri] so equivalent `file:` and `package:` URIs match.
String _canonicalLibraryUri(
  String libraryUri, {
  required String packageName,
  required String normalizedLibPath,
}) {
  final uri = Uri.tryParse(libraryUri);
  if (uri == null) {
    return libraryUri;
  }
  if (uri.isScheme('file')) {
    final filePath = path.normalize(uri.toFilePath());
    if (path.isWithin(normalizedLibPath, filePath)) {
      final relativePath = path.relative(filePath, from: normalizedLibPath);
      return Uri(
        scheme: 'package',
        pathSegments: [packageName, ...path.split(relativePath)],
      ).toString();
    }
    return Uri.file(filePath).toString();
  }
  if (uri.isScheme('package')) {
    return uri.normalizePath().toString();
  }
  return libraryUri;
}

/// The declarations the types in [node] refer to, by name and library.
Iterable<(String, String)> _referencedDeclarations(
  Object? node,
  String Function(String) normalizeUri,
) sync* {
  switch (node) {
    case {
      'kind': 'interface',
      'name': final String name,
      'libraryUri': final String libraryUri,
    }:
      yield (name, normalizeUri(libraryUri));
      for (final value in (node as Map).values) {
        yield* _referencedDeclarations(value, normalizeUri);
      }
    case Map():
      for (final value in node.values) {
        yield* _referencedDeclarations(value, normalizeUri);
      }
    case List():
      for (final value in node) {
        yield* _referencedDeclarations(value, normalizeUri);
      }
  }
}
