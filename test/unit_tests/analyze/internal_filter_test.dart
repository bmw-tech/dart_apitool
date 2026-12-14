import 'dart:io';

import 'package:api_summary/api_summary.dart' as api_summary;
import 'package:dart_apitool/src/analyze/api_summary_package_api_adapter.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

void main() {
  final packagePath = path.join(Directory.systemTemp.path, 'my_pkg');
  final apiFileUri = Uri.file(
    path.join(packagePath, 'lib', 'src', 'api.dart'),
  ).toString();
  final otherFileUri = Uri.file(
    path.join(packagePath, 'lib', 'src', 'other.dart'),
  ).toString();
  final unnormalizedApiFileUri =
      '${Uri.file(path.join(packagePath, 'lib', 'src'))}/nested/../api.dart';

  api_summary.ApiClass makeClass(
    String name, {
    String? locationUri,
    api_summary.ApiDeclarationStatus status =
        api_summary.ApiDeclarationStatus.public,
    bool isInternal = false,
    api_summary.ApiType? supertype,
    List<api_summary.ApiExecutable> constructors = const [],
    List<api_summary.ApiExecutable> methods = const [],
  }) => api_summary.ApiClass(
    name: name,
    locationUri: locationUri,
    status: status,
    typeParameters: const {},
    supertype: supertype,
    interfaces: const [],
    mixins: const [],
    modifiers: const [],
    constructors: constructors,
    methods: methods,
    facets: [
      if (isInternal)
        api_summary.MetaContractFacet([api_summary.MetaContract.internal]),
    ],
  );

  api_summary.ApiExecutable makeExecutable(
    String name, {
    required api_summary.ApiType returnType,
    api_summary.ApiExecutableKind kind = api_summary.ApiExecutableKind.function,
    String? locationUri,
    bool isStatic = false,
    bool isInternal = false,
  }) => api_summary.ApiExecutable(
    name: name,
    locationUri: locationUri,
    kind: kind,
    typeParameters: const {},
    returnType: returnType,
    parameters: const [],
    isStatic: isStatic,
    facets: [
      if (isInternal)
        api_summary.MetaContractFacet([api_summary.MetaContract.internal]),
    ],
  );

  group('filterInternalDeclarations', () {
    test(
      'matches referenced internal declarations across file and package URIs',
      () {
        final summary = api_summary.ApiSummary(
          name: 'my_pkg',
          libraries: [
            api_summary.ApiLibrary(
              uri: 'package:my_pkg/my_pkg.dart',
              isPublicEntryPoint: true,
              classes: [
                makeClass(
                  'InternalFromFile',
                  locationUri: apiFileUri,
                  isInternal: true,
                ),
                makeClass(
                  'InternalFromPackage',
                  locationUri: 'package:my_pkg/src/api.dart',
                  isInternal: true,
                ),
                makeClass(
                  'InternalFromFile',
                  locationUri: otherFileUri,
                  isInternal: true,
                ),
              ],
              enums: const [],
              mixins: const [],
              extensions: const [],
              extensionTypes: const [],
              functions: [
                makeExecutable(
                  'usePackageRef',
                  returnType: api_summary.ApiInterfaceType(
                    name: 'InternalFromFile',
                    libraryUri: 'package:my_pkg/src/api.dart',
                    typeArguments: const [],
                    isNullable: false,
                  ),
                ),
                makeExecutable(
                  'useFileRef',
                  returnType: api_summary.ApiInterfaceType(
                    name: 'InternalFromPackage',
                    libraryUri: unnormalizedApiFileUri,
                    typeArguments: const [],
                    isNullable: false,
                  ),
                ),
              ],
              typeAliases: const [],
            ),
          ],
        );

        final filtered = filterInternalDeclarations(
          summary,
          packageName: 'my_pkg',
          packagePath: packagePath,
        );
        final classes = filtered.libraries.single.classes;
        expect(
          classes.map((c) => (c.name, c.locationUri)),
          unorderedEquals([
            ('InternalFromFile', apiFileUri),
            ('InternalFromPackage', 'package:my_pkg/src/api.dart'),
          ]),
        );
      },
    );

    test('matches nonPublic declarations when library URI is a file URI and '
        'reference uses a package URI', () {
      final summary = api_summary.ApiSummary(
        name: 'my_pkg',
        libraries: [
          api_summary.ApiLibrary(
            uri: apiFileUri,
            isPublicEntryPoint: false,
            classes: [
              makeClass(
                '_Private',
                status: api_summary.ApiDeclarationStatus.nonPublic,
              ),
            ],
            enums: const [],
            mixins: const [],
            extensions: const [],
            extensionTypes: const [],
            functions: const [],
            typeAliases: const [],
          ),
          api_summary.ApiLibrary(
            uri: 'package:my_pkg/my_pkg.dart',
            isPublicEntryPoint: true,
            classes: const [],
            enums: const [],
            mixins: const [],
            extensions: const [],
            extensionTypes: const [],
            functions: [
              makeExecutable(
                'exposePrivate',
                returnType: api_summary.ApiInterfaceType(
                  name: '_Private',
                  libraryUri: 'package:my_pkg/src/api.dart',
                  typeArguments: const [],
                  isNullable: false,
                ),
              ),
            ],
            typeAliases: const [],
          ),
        ],
      );

      final filtered = filterInternalDeclarations(
        summary,
        packageName: 'my_pkg',
        packagePath: packagePath,
      );
      final srcLib = filtered.libraries.singleWhere((l) => l.uri == apiFileUri);
      expect(srcLib.classes.map((c) => c.name), ['_Private']);
    });

    test(
      'drops internal unnamed extensions without dropping public unnamed ones',
      () {
        final summary = api_summary.ApiSummary(
          name: 'my_pkg',
          libraries: [
            api_summary.ApiLibrary(
              uri: 'package:my_pkg/my_pkg.dart',
              isPublicEntryPoint: true,
              classes: const [],
              enums: const [],
              mixins: const [],
              extensions: [
                api_summary.ApiExtension(
                  name: '',
                  locationUri: 'package:my_pkg/my_pkg.dart',
                  typeParameters: const {},
                  extendedType: api_summary.ApiInterfaceType(
                    name: 'String',
                    libraryUri: 'dart:core',
                    typeArguments: const [],
                    isNullable: false,
                  ),
                  methods: [
                    makeExecutable(
                      'publicExt',
                      kind: api_summary.ApiExecutableKind.method,
                      returnType: const api_summary.ApiVoidType(),
                    ),
                  ],
                ),
                api_summary.ApiExtension(
                  name: '',
                  locationUri: 'package:my_pkg/my_pkg.dart',
                  typeParameters: const {},
                  extendedType: api_summary.ApiInterfaceType(
                    name: 'int',
                    libraryUri: 'dart:core',
                    typeArguments: const [],
                    isNullable: false,
                  ),
                  methods: [
                    makeExecutable(
                      'internalExt',
                      kind: api_summary.ApiExecutableKind.method,
                      returnType: const api_summary.ApiVoidType(),
                    ),
                  ],
                  facets: [
                    api_summary.MetaContractFacet([
                      api_summary.MetaContract.internal,
                    ]),
                  ],
                ),
              ],
              extensionTypes: const [],
              functions: const [],
              typeAliases: const [],
            ),
          ],
        );

        final filtered = filterInternalDeclarations(
          summary,
          packageName: 'my_pkg',
          packagePath: packagePath,
        );
        final extensions = filtered.libraries.single.extensions;
        expect(extensions, hasLength(1));
        expect(extensions.single.methods.map((m) => m.name), ['publicExt']);
      },
    );

    test('handles @internal libraries and strips internal members from kept '
        'declarations', () {
      final summary = api_summary.ApiSummary(
        name: 'my_pkg',
        libraries: [
          api_summary.ApiLibrary(
            uri: 'package:my_pkg/internal.dart',
            isPublicEntryPoint: true,
            facets: [
              api_summary.MetaContractFacet([
                api_summary.MetaContract.internal,
              ]),
            ],
            classes: [
              makeClass(
                'UnusedInInternalLib',
                locationUri: 'package:my_pkg/internal.dart',
              ),
              makeClass(
                'ReferencedInInternalLib',
                locationUri: 'package:my_pkg/internal.dart',
                methods: [
                  makeExecutable(
                    'visible',
                    kind: api_summary.ApiExecutableKind.method,
                    returnType: const api_summary.ApiVoidType(),
                  ),
                  makeExecutable(
                    'secret',
                    kind: api_summary.ApiExecutableKind.method,
                    returnType: const api_summary.ApiVoidType(),
                    isInternal: true,
                  ),
                ],
              ),
            ],
            enums: const [],
            mixins: const [],
            extensions: const [],
            extensionTypes: const [],
            functions: const [],
            typeAliases: const [],
          ),
          api_summary.ApiLibrary(
            uri: 'package:my_pkg/my_pkg.dart',
            isPublicEntryPoint: true,
            classes: const [],
            enums: const [],
            mixins: const [],
            extensions: const [],
            extensionTypes: const [],
            functions: [
              makeExecutable(
                'getReferenced',
                returnType: api_summary.ApiInterfaceType(
                  name: 'ReferencedInInternalLib',
                  libraryUri: 'package:my_pkg/internal.dart',
                  typeArguments: const [],
                  isNullable: false,
                ),
              ),
            ],
            typeAliases: const [],
          ),
        ],
      );

      final filtered = filterInternalDeclarations(
        summary,
        packageName: 'my_pkg',
        packagePath: packagePath,
      );
      final internalLib = filtered.libraries.singleWhere(
        (l) => l.uri == 'package:my_pkg/internal.dart',
      );
      expect(internalLib.classes.map((c) => c.name), [
        'ReferencedInInternalLib',
      ]);
      expect(internalLib.classes.single.methods.map((m) => m.name), [
        'visible',
      ]);
    });

    test('strips @internal methods on referenced @internal classes without '
        'dropping their constructors or leaking method-only types', () {
      final summary = api_summary.ApiSummary(
        name: 'my_pkg',
        libraries: [
          api_summary.ApiLibrary(
            uri: 'package:my_pkg/my_pkg.dart',
            isPublicEntryPoint: true,
            classes: [
              makeClass(
                'InternalBase',
                locationUri: 'package:my_pkg/src/base.dart',
                isInternal: true,
                constructors: [
                  makeExecutable(
                    'new',
                    kind: api_summary.ApiExecutableKind.constructor,
                    returnType: api_summary.ApiInterfaceType(
                      name: 'InternalBase',
                      libraryUri: 'package:my_pkg/src/base.dart',
                      typeArguments: const [],
                      isNullable: false,
                    ),
                    // Synthetic default constructors inherit @internal from
                    // the enclosing class in api_summary.
                    isInternal: true,
                  ),
                ],
                methods: [
                  makeExecutable(
                    'visible',
                    kind: api_summary.ApiExecutableKind.method,
                    returnType: const api_summary.ApiVoidType(),
                  ),
                  makeExecutable(
                    'internalHook',
                    kind: api_summary.ApiExecutableKind.method,
                    returnType: api_summary.ApiInterfaceType(
                      name: 'OnlyViaInternalMethod',
                      libraryUri: 'package:my_pkg/src/base.dart',
                      typeArguments: const [],
                      isNullable: false,
                    ),
                    isInternal: true,
                  ),
                ],
              ),
              makeClass(
                'OnlyViaInternalMethod',
                locationUri: 'package:my_pkg/src/base.dart',
                isInternal: true,
              ),
              makeClass(
                'PublicSub',
                locationUri: 'package:my_pkg/my_pkg.dart',
                supertype: api_summary.ApiInterfaceType(
                  name: 'InternalBase',
                  libraryUri: 'package:my_pkg/src/base.dart',
                  typeArguments: const [],
                  isNullable: false,
                ),
              ),
            ],
            enums: const [],
            mixins: const [],
            extensions: const [],
            extensionTypes: const [],
            functions: const [],
            typeAliases: const [],
          ),
        ],
      );

      final filtered = filterInternalDeclarations(
        summary,
        packageName: 'my_pkg',
        packagePath: packagePath,
      );
      final classes = filtered.libraries.single.classes;
      expect(
        classes.map((c) => c.name),
        unorderedEquals(['InternalBase', 'PublicSub']),
      );
      final base = classes.singleWhere((c) => c.name == 'InternalBase');
      expect(base.constructors.map((c) => c.name), ['new']);
      expect(base.methods.map((m) => m.name), ['visible']);
    });

    test(
      'preserves synthetic values getter on referenced @internal enums while '
      'stripping explicit @internal methods',
      () {
        final enumType = api_summary.ApiInterfaceType(
          name: 'InternalEnum',
          libraryUri: 'package:my_pkg/src/enum.dart',
          typeArguments: const [],
          isNullable: false,
        );
        final summary = api_summary.ApiSummary(
          name: 'my_pkg',
          libraries: [
            api_summary.ApiLibrary(
              uri: 'package:my_pkg/my_pkg.dart',
              isPublicEntryPoint: true,
              classes: const [],
              enums: [
                makeClass(
                  'InternalEnum',
                  locationUri: 'package:my_pkg/src/enum.dart',
                  isInternal: true,
                  methods: [
                    makeExecutable(
                      'values',
                      kind: api_summary.ApiExecutableKind.getter,
                      returnType: api_summary.ApiInterfaceType(
                        name: 'List',
                        libraryUri: 'dart:core',
                        typeArguments: [enumType],
                        isNullable: false,
                      ),
                      isStatic: true,
                      // Synthetic enum values getter inherits @internal from
                      // the enclosing enum in api_summary.
                      isInternal: true,
                    ),
                    makeExecutable(
                      'a',
                      kind: api_summary.ApiExecutableKind.getter,
                      returnType: enumType,
                      isStatic: true,
                    ),
                    makeExecutable(
                      'secret',
                      kind: api_summary.ApiExecutableKind.method,
                      returnType: const api_summary.ApiVoidType(),
                      isInternal: true,
                    ),
                  ],
                ),
              ],
              mixins: const [],
              extensions: const [],
              extensionTypes: const [],
              functions: [makeExecutable('getEnum', returnType: enumType)],
              typeAliases: const [],
            ),
          ],
        );

        final filtered = filterInternalDeclarations(
          summary,
          packageName: 'my_pkg',
          packagePath: packagePath,
        );
        final keptEnum = filtered.libraries.single.enums.single;
        expect(
          keptEnum.methods.map((m) => m.name),
          unorderedEquals(['values', 'a']),
        );
      },
    );
  });
}
