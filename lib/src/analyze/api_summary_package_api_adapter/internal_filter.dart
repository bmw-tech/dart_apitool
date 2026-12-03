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
/// Members annotated with `@internal` are removed from declarations that are
/// not internal themselves. Declarations that are `@internal` or non-public
/// are kept only as long as the remaining API still refers to them, e.g. an
/// `@internal` class returned by a public function.
api_summary.ApiSummary _withoutInternalDeclarations(
  api_summary.ApiSummary summary,
) {
  final json = summary.toJson();
  final libraries = (json['libraries'] as List).cast<Map<String, dynamic>>();

  var removedMembers = false;
  // Declarations that may only be part of the API if they are referenced.
  final candidates = <(String, String), Map<String, dynamic>>{};
  final roots = <Map<String, dynamic>>[];
  for (final library in libraries) {
    final libraryUri = library['uri'] as String;
    for (final key in _declarationListKeys) {
      for (final declaration in _jsonList(library[key])) {
        final status = declaration['status'];
        if (status == api_summary.ApiDeclarationStatus.referenced.name) {
          continue;
        }
        final isInternal = _hasInternalFacet(declaration);
        if (!isInternal) {
          for (final memberKey in _memberListKeys) {
            final members = _jsonList(declaration[memberKey]);
            if (members.any(_hasInternalFacet)) {
              removedMembers = true;
              declaration[memberKey] = members
                  .where((member) => !_hasInternalFacet(member))
                  .toList();
            }
          }
        }
        if (isInternal ||
            status == api_summary.ApiDeclarationStatus.nonPublic.name) {
          candidates[_declarationId(declaration, libraryUri)] = declaration;
        } else {
          roots.add(declaration);
        }
      }
    }
  }
  if (candidates.isEmpty && !removedMembers) {
    return summary;
  }

  final kept = <(String, String)>{};
  final pending = [...roots];
  while (pending.isNotEmpty) {
    for (final reference in _referencedDeclarations(pending.removeLast())) {
      final candidate = candidates[reference];
      if (candidate != null && kept.add(reference)) {
        pending.add(candidate);
      }
    }
  }

  for (final library in libraries) {
    final libraryUri = library['uri'] as String;
    for (final key in _declarationListKeys) {
      final declarations = _jsonList(library[key]);
      if (declarations.isEmpty) continue;
      library[key] = declarations.where((declaration) {
        final id = _declarationId(declaration, libraryUri);
        return !candidates.containsKey(id) || kept.contains(id);
      }).toList();
    }
  }
  return api_summary.ApiSummary.fromJson(json);
}

List<Map<String, dynamic>> _jsonList(Object? value) =>
    (value as List?)?.cast<Map<String, dynamic>>() ?? const [];

bool _hasInternalFacet(Map<String, dynamic> declaration) =>
    _jsonList(declaration['facets']).any(
      (facet) =>
          (facet['contracts'] as List?)?.contains(
            api_summary.MetaContract.internal.name,
          ) ??
          false,
    );

(String, String) _declarationId(
  Map<String, dynamic> declaration,
  String libraryUri,
) => (
  declaration['name'] as String,
  declaration['locationUri'] as String? ?? libraryUri,
);

/// The declarations the types in [node] refer to, by name and library.
Iterable<(String, String)> _referencedDeclarations(Object? node) sync* {
  switch (node) {
    case {'name': final String name, 'libraryUri': final String libraryUri}:
      yield (name, libraryUri);
      for (final value in (node as Map).values) {
        yield* _referencedDeclarations(value);
      }
    case Map():
      for (final value in node.values) {
        yield* _referencedDeclarations(value);
      }
    case List():
      for (final value in node) {
        yield* _referencedDeclarations(value);
      }
  }
}
