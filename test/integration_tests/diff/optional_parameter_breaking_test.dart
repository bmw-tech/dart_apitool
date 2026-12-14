import 'dart:io';

import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

void main() {
  group('adding optional parameters to overridable vs non-overridable members', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'dart_apitool_optional_param_breaking_',
      );
    });

    tearDown(() async {
      await tempDir.delete(recursive: true);
    });

    var diffCounter = 0;

    Future<PackageApiDiffResult> diffSources(
      String oldSource,
      String newSource, {
      PackageApiDifferOptions options = const PackageApiDifferOptions(),
    }) async {
      final runId = diffCounter++;
      Future<PackageApi> analyze(String source, String dirName) async {
        final packageDir = Directory(p.join(tempDir.path, '${dirName}_$runId'));
        final libDir = Directory(p.join(packageDir.path, 'lib'));
        await libDir.create(recursive: true);
        await File(p.join(packageDir.path, 'pubspec.yaml')).writeAsString('''
name: opt_param_pkg
version: 1.0.0
environment:
  sdk: ^3.12.0
''');
        await File(
          p.join(libDir.path, 'opt_param_pkg.dart'),
        ).writeAsString(source);
        return PackageApiAnalyzer(
          packagePath: packageDir.path,
        ).analyzePrepared();
      }

      final oldApi = await analyze(oldSource, 'v1');
      final newApi = await analyze(newSource, 'v2');
      return PackageApiDiffer(
        options: options,
      ).diff(oldApi: oldApi, newApi: newApi);
    }

    ApiChange changeFor(
      PackageApiDiffResult diff,
      String ownerName,
      String methodName,
    ) {
      return diff.apiChanges.singleWhere(
        (c) =>
            c.changeCode == ApiChangeCode.ce02 &&
            c.contextTrace.any((d) => d.name == ownerName) &&
            c.contextTrace.any((d) => d.name == methodName),
      );
    }

    test(
      'is breaking for instance methods on classes and mixins that can be extended or implemented',
      () async {
        final diff = await diffSources(
          '''
class ConcreteClass {
  void run() {}
}

abstract class AbstractNotInput {
  void run();
}

base class BaseClass {
  void run() {}
}

interface class InterfaceClass {
  void run() {}
}

mixin PlainMixin {
  void run() {}
}

base mixin BaseMixin {
  void run() {}
}

mixin class MixinClass {
  void run() {}
}
''',
          '''
class ConcreteClass {
  void run([int? extra]) {}
}

abstract class AbstractNotInput {
  void run({int? extra});
}

base class BaseClass {
  void run([int? extra]) {}
}

interface class InterfaceClass {
  void run({int? extra}) {}
}

mixin PlainMixin {
  void run([int? extra]) {}
}

base mixin BaseMixin {
  void run({int? extra}) {}
}

mixin class MixinClass {
  void run([int? extra]) {}
}
''',
        );

        for (final owner in [
          'ConcreteClass',
          'AbstractNotInput',
          'BaseClass',
          'InterfaceClass',
          'PlainMixin',
          'BaseMixin',
          'MixinClass',
        ]) {
          final change = changeFor(diff, owner, 'run');
          expect(
            change.isBreaking,
            isTrue,
            reason: '$owner.run should be breaking',
          );
          expect(change.type, ApiChangeType.addBreaking);
        }
      },
    );

    test(
      'is non-breaking for final classes, enums, extensions, extension types, statics, constructors, and top-level functions',
      () async {
        final diff = await diffSources(
          '''
void topLevel() {}

class ConcreteClass {
  ConcreteClass();
  static void helper() {}
}

final class FinalClass {
  void run() {}
}

abstract final class AbstractFinalClass {
  void run();
}

enum MyEnum {
  a;
  void run() {}
}

extension MyExtension on int {
  void run() {}
}

extension type MyExtensionType(int value) {
  void run() {}
}
''',
          '''
void topLevel([int? extra]) {}

class ConcreteClass {
  ConcreteClass([int? extra]);
  static void helper({int? extra}) {}
}

final class FinalClass {
  void run([int? extra]) {}
}

abstract final class AbstractFinalClass {
  void run({int? extra});
}

enum MyEnum {
  a;
  void run([int? extra]) {}
}

extension MyExtension on int {
  void run({int? extra}) {}
}

extension type MyExtensionType(int value) {
  void run([int? extra]) {}
}
''',
        );

        final topLevelChange = diff.apiChanges.singleWhere(
          (c) =>
              c.changeCode == ApiChangeCode.ce02 &&
              c.contextTrace.any((d) => d.name == 'topLevel'),
        );
        expect(topLevelChange.isBreaking, isFalse);

        for (final (owner, member) in [
          ('ConcreteClass', 'new'),
          ('ConcreteClass', 'helper'),
          ('FinalClass', 'run'),
          ('AbstractFinalClass', 'run'),
          ('MyEnum', 'run'),
          ('MyExtension', 'run'),
          ('MyExtensionType', 'run'),
        ]) {
          final change = changeFor(diff, owner, member);
          expect(
            change.isBreaking,
            isFalse,
            reason: '$owner.$member should be non-breaking',
          );
          expect(change.type, ApiChangeType.addCompatibleMinor);
        }
      },
    );

    test(
      'is non-breaking for sealed class with final subtypes, breaking when a subtype is non-final',
      () async {
        final sealedFinalDiff = await diffSources(
          '''
sealed class ClosedBase {
  void run() {}
}

final class ClosedSub extends ClosedBase {}
''',
          '''
sealed class ClosedBase {
  void run([int? extra]) {}
}

final class ClosedSub extends ClosedBase {}
''',
        );
        expect(
          changeFor(sealedFinalDiff, 'ClosedBase', 'run').isBreaking,
          isFalse,
        );
        expect(
          changeFor(sealedFinalDiff, 'ClosedSub', 'run').isBreaking,
          isFalse,
        );

        final sealedOpenDiff = await diffSources(
          '''
sealed class OpenBase {
  void run() {}
}

class OpenSub extends OpenBase {}
''',
          '''
sealed class OpenBase {
  void run([int? extra]) {}
}

class OpenSub extends OpenBase {}
''',
        );
        expect(
          changeFor(sealedOpenDiff, 'OpenBase', 'run').isBreaking,
          isFalse,
        );
        expect(changeFor(sealedOpenDiff, 'OpenSub', 'run').isBreaking, isTrue);
      },
    );

    test(
      'respects doIgnoreRequiredness for overridable instance methods',
      () async {
        final diff = await diffSources(
          '''
class ConcreteClass {
  void run() {}
}
''',
          '''
class ConcreteClass {
  void run([int? extra]) {}
}
''',
          options: const PackageApiDifferOptions(doIgnoreRequiredness: true),
        );

        final change = changeFor(diff, 'ConcreteClass', 'run');
        expect(change.isBreaking, isFalse);
      },
    );

    test(
      'is non-breaking when removing final and adding an optional parameter in the same release',
      () async {
        final diff = await diffSources(
          '''
final class WasFinal {
  void run() {}
}
''',
          '''
class WasFinal {
  void run([int? extra]) {}
}
''',
        );

        final change = changeFor(diff, 'WasFinal', 'run');
        expect(change.isBreaking, isFalse);
      },
    );
  });
}
