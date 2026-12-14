import 'package:freezed_annotation/freezed_annotation.dart';

part 'package_dependency.freezed.dart';

@freezed
/// represents a package dependency
sealed class PackageDependency with _$PackageDependency {
  factory PackageDependency({
    /// name of the package
    required String packageName,

    /// String representation of the version range. Can be null if the dependency is a path or git dependency
    required String? packageVersion,

    /// whether types of this dependency are part of the public API of the
    /// package (e.g. re-exported or used in public signatures)
    @Default(false) bool isReferencedInPublicApi,
  }) = _PackageDependency;
}
