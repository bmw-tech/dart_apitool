import 'dart:io';

import 'package:dart_apitool/api_tool.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../helper/integration_test_helper.dart';

/// Checks the rules of the Dart SemVer guide
/// (https://dart.dev/tools/pub/semver-rules).
void main() {
  late Directory tempDir;
  late PackageApiDiffResult diffResult;

  Future<PackageApi> analyzeSource(String dirName, String source) async {
    final packageDir = Directory(p.join(tempDir.path, dirName));
    final libDir = Directory(p.join(packageDir.path, 'lib'));
    await libDir.create(recursive: true);
    await File(p.join(packageDir.path, 'pubspec.yaml')).writeAsString('''
name: semver_guide
version: 1.0.0
environment:
  sdk: ^3.12.0
''');
    await File(p.join(libDir.path, 'semver_guide.dart')).writeAsString(source);
    return PackageApiAnalyzer(packagePath: packageDir.path).analyzePrepared();
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('dart_apitool_semver_');
    diffResult = PackageApiDiffer().diff(
      oldApi: await analyzeSource('old', _oldSource),
      newApi: await analyzeSource('new', _newSource),
    );
  });

  tearDownAll(() async {
    await tempDir.delete(recursive: true);
  });

  /// returns the changes of the declaration named [name] (directly affected
  /// or as part of the context) with the given [code]
  List<ApiChange> changesOf(String name, ApiChangeCode code) => diffResult
      .apiChanges
      .where(
        (change) =>
            change.changeCode == code &&
            (change.affectedDeclaration?.name == name ||
                change.contextTrace.any((d) => d.name == name)),
      )
      .toList();

  void expectBreaking(String name, ApiChangeCode code) {
    final changes = changesOf(name, code);
    expect(changes, isNotEmpty, reason: '$name: expected ${code.code}');
    expect(
      changes.any((c) => c.isBreaking),
      isTrue,
      reason: '$name: expected ${code.code} to be breaking but got $changes',
    );
  }

  void expectNonBreaking(String name, ApiChangeCode code) {
    final changes = changesOf(name, code);
    expect(changes, isNotEmpty, reason: '$name: expected ${code.code}');
    expect(
      changes.any((c) => c.isBreaking),
      isFalse,
      reason:
          '$name: expected ${code.code} to be non-breaking but got $changes',
    );
  }

  void expectNoChange(String name, ApiChangeCode code) {
    expect(changesOf(name, code), isEmpty, reason: '$name: ${code.code}');
  }

  group('adding instance members', () {
    test('is breaking for classes that can be implemented', () {
      expectBreaking('Unrestricted', ApiChangeCode.ce11);
      expectBreaking('Unrestricted', ApiChangeCode.cf02);
      expectBreaking('InterfaceClass', ApiChangeCode.ce11);
    });
    test('is non-breaking for final classes', () {
      expectNonBreaking('FinalClass', ApiChangeCode.ce11);
      expectNonBreaking('FinalClass', ApiChangeCode.cf02);
    });
    test('is non-breaking for concrete base classes', () {
      expectNonBreaking('BaseClass', ApiChangeCode.ce11);
    });
    test('is breaking for abstract base classes and mixins', () {
      // the model can't tell if the new member is abstract
      expectBreaking('AbstractBaseClass', ApiChangeCode.ce11);
      expectBreaking('SomeMixin', ApiChangeCode.ce11);
    });
    test('is non-breaking for enums, extensions and extension types', () {
      expectNonBreaking('SomeEnum', ApiChangeCode.ce11);
      expectNonBreaking('SomeExtension', ApiChangeCode.ce11);
      expectNonBreaking('SomeExtensionType', ApiChangeCode.ce11);
    });
    test('depends on the public subtypes of sealed classes', () {
      expectNonBreaking('SealedWithFinalSubtypes', ApiChangeCode.cf02);
      expectBreaking('SealedWithOpenSubtype', ApiChangeCode.cf02);
    });
    test('is non-breaking for static members', () {
      expect(
        changesOf(
          'Unrestricted',
          ApiChangeCode.cf02,
        ).where((c) => c.affectedDeclaration?.name == 'staticAdded').single,
        predicate<ApiChange>((c) => !c.isBreaking),
      );
    });
    test(
      'gaining a setter is breaking for classes that can be implemented',
      () {
        expectBreaking('GainsSetter', ApiChangeCode.cf08);
        expectNonBreaking('FinalGainsSetter', ApiChangeCode.cf08);
      },
    );
  });

  group('enums', () {
    test('adding a value is breaking', () {
      expectBreaking('SomeEnum', ApiChangeCode.cf02);
    });
  });

  group('sealed', () {
    test('adding a direct subtype is breaking', () {
      expectBreaking('Shape', ApiChangeCode.ci15);
    });
    test('removing sealed is breaking', () {
      expectBreaking('WasSealed', ApiChangeCode.ci11);
    });
  });

  group('class modifiers', () {
    test('adding base, interface or final is breaking', () {
      expectBreaking('BecomesBase', ApiChangeCode.ci13);
      expectBreaking('BecomesInterface', ApiChangeCode.ci13);
      expectBreaking('BecomesFinal', ApiChangeCode.ci13);
    });
    test('loosening final is non-breaking', () {
      expectNonBreaking('WasFinal', ApiChangeCode.ci13);
      expectNonBreaking('FinalToBase', ApiChangeCode.ci13);
    });
    test('removing mixin is breaking, adding it is not', () {
      expectBreaking('WasMixinClass', ApiChangeCode.ci13);
      expectNonBreaking('BecomesMixinClass', ApiChangeCode.ci13);
    });
    test('adding abstract to a class with a constructor is breaking', () {
      expectBreaking('BecomesAbstract', ApiChangeCode.ci14);
      expectNonBreaking('NoLongerAbstract', ApiChangeCode.ci14);
    });
    test('adding a mixin superclass constraint is breaking', () {
      expectBreaking('ConstrainedMixin', ApiChangeCode.ci16);
    });
  });

  group('signatures of overridable members', () {
    test('adding an optional parameter', () {
      expectBreaking('Overridable', ApiChangeCode.ce02);
      expectNonBreaking('NotOverridable', ApiChangeCode.ce02);
      expectNonBreaking('addOptionalTopLevel', ApiChangeCode.ce02);
    });
    test('widening a parameter type', () {
      expectBreaking('Overridable', ApiChangeCode.ce08);
      expectNonBreaking('NotOverridable', ApiChangeCode.ce08);
      expectNonBreaking('widenTopLevel', ApiChangeCode.ce08);
    });
    test('making a parameter optional', () {
      expectBreaking('Overridable', ApiChangeCode.ce05);
      expectNonBreaking('NotOverridable', ApiChangeCode.ce05);
    });
    test('narrowing a return type', () {
      expectBreaking('Overridable', ApiChangeCode.ce09);
      expectNonBreaking('NotOverridable', ApiChangeCode.ce09);
      expectNonBreaking('narrowTopLevel', ApiChangeCode.ce09);
    });
    test('narrowing the type of a getter', () {
      expectBreaking('Overridable', ApiChangeCode.cf04);
      expectNonBreaking('NotOverridable', ApiChangeCode.cf04);
    });
  });

  group('return types', () {
    test('changing away from dynamic is breaking', () {
      expectBreaking('fromDynamic', ApiChangeCode.ce09);
    });
    test('changing from void to a value is non-breaking', () {
      expectNonBreaking('fromVoid', ApiChangeCode.ce09);
    });
    test('changing to void is breaking', () {
      expectBreaking('toVoid', ApiChangeCode.ce09);
    });
    test('changing to Never is non-breaking', () {
      expectNonBreaking('toNever', ApiChangeCode.ce09);
    });
  });

  group('variables', () {
    test('narrowing a const or final variable is non-breaking', () {
      expectNonBreaking('constNum', ApiChangeCode.cf04);
      expectNonBreaking('finalNum', ApiChangeCode.cf04);
    });
    test('changing the type of a mutable variable is breaking', () {
      expectBreaking('mutableNum', ApiChangeCode.cf04);
    });
  });

  group('constructors', () {
    test('removing const is breaking, adding it is not', () {
      expectBreaking('ConstPoint', ApiChangeCode.ce18);
      expectNonBreaking('NonConstPoint', ApiChangeCode.ce18);
    });

    test(
      'changes of private classes that can not be named are non-breaking',
      () {
        expectNonBreaking('_HiddenScope', ApiChangeCode.ce18);
        expectNonBreaking('_HiddenScope', ApiChangeCode.cf02);
      },
    );

    test('private classes named by a public type alias are checked', () {
      expectBreaking('_VisibleScopeImpl', ApiChangeCode.ce18);
    });
  });

  group('generics', () {
    test('making a non overridable function generic is non-breaking', () {
      expectNonBreaking('logValue', ApiChangeCode.ci06);
      // `T` accepts everything `Object?` accepted
      expectNonBreaking('logValue', ApiChangeCode.ce08);
    });
    test('making an overridable method generic is breaking', () {
      expectBreaking('Logger', ApiChangeCode.ci06);
    });
    test('adding or tightening a bound is breaking', () {
      expectBreaking('Store', ApiChangeCode.ci18);
    });
    test('loosening a bound of a type is non-breaking', () {
      expectNonBreaking('LooseStore', ApiChangeCode.ci18);
      expectNonBreaking('pickTopLevel', ApiChangeCode.ci18);
    });
    test('loosening a bound of an overridable method is breaking', () {
      expectBreaking('Picker', ApiChangeCode.ci18);
    });
  });

  group('extensions', () {
    test('narrowing the extended type is breaking', () {
      expectBreaking('NarrowedExtension', ApiChangeCode.ci17);
    });
    test('widening the extended type is non-breaking', () {
      expectNonBreaking('WidenedExtension', ApiChangeCode.ci17);
    });
  });

  group('typedefs', () {
    test('removing a typedef is breaking', () {
      expectBreaking('RemovedAlias', ApiChangeCode.ct01);
    });
    test('adding a typedef is non-breaking', () {
      expectNonBreaking('AddedAlias', ApiChangeCode.ct02);
    });
    test('changing the aliased type is breaking', () {
      expectBreaking('ChangedAlias', ApiChangeCode.ct03);
    });
    test(
      'replacing a class by an alias of a renamed class is non-breaking',
      () {
        expectNonBreaking('OldName', ApiChangeCode.ct04);
        expectNoChange('OldName', ApiChangeCode.ci01);
      },
    );
    test(
      'promoting an alias of a private class to a class is non-breaking',
      () {
        expectNonBreaking('Promoted', ApiChangeCode.ct04);
        expect(
          diffResult.apiChanges
              .where((c) => c.isBreaking)
              .where(
                (c) =>
                    c.affectedDeclaration?.name == '_PromotedImpl' ||
                    c.contextTrace.any(
                      (d) => d.name == '_PromotedImpl' || d.name == 'Promoted',
                    ),
              ),
          isEmpty,
        );
      },
    );
  });
}

const _oldSource = r'''
class Unrestricted {
  void a() {}
}

abstract interface class InterfaceClass {
  void a();
}

final class FinalClass {
  void a() {}
}

base class BaseClass {
  void a() {}
}

abstract base class AbstractBaseClass {
  void a();
}

mixin SomeMixin {
  void a() {}
}

enum SomeEnum {
  x,
  y;

  void a() {}
}

extension SomeExtension on String {
  void a() {}
}

extension type SomeExtensionType(int value) {
  void a() {}
}

sealed class SealedWithFinalSubtypes {}

final class FinalSubtype extends SealedWithFinalSubtypes {}

sealed class SealedWithOpenSubtype {}

class OpenSubtype extends SealedWithOpenSubtype {}

class GainsSetter {
  int get x => 0;
}

final class FinalGainsSetter {
  int get x => 0;
}

sealed class Shape {}

final class Circle extends Shape {}

final class Square extends Shape {}

sealed class WasSealed {}

final class WasSealedSubtype extends WasSealed {}

class BecomesBase {}

class BecomesInterface {}

class BecomesFinal {}

final class WasFinal {}

final class FinalToBase {}

mixin class WasMixinClass {}

class BecomesMixinClass {}

class BecomesAbstract {}

abstract class NoLongerAbstract {}

class Host {}

mixin ConstrainedMixin {}

class Overridable {
  void addOptional(int a) {}
  void widen(int a) {}
  void makeOptional(int a) {}
  num narrow() => 1;
  final num value = 1;
}

final class NotOverridable {
  void addOptional(int a) {}
  void widen(int a) {}
  void makeOptional(int a) {}
  num narrow() => 1;
  final num value = 1;
}

void addOptionalTopLevel(int a) {}

void widenTopLevel(int a) {}

num narrowTopLevel() => 1;

dynamic fromDynamic() => 1;

void fromVoid() {}

int toVoid() => 1;

int toNever() => 1;

const num constNum = 1;

final num finalNum = 1;

num mutableNum = 1;

class ConstPoint {
  const ConstPoint();
}

// private class that is part of the public API but can't be named
_HiddenScope hiddenScope() => const _HiddenScope();

class _HiddenScope {
  const _HiddenScope();
  int get value => 1;
}

// private class that can be named through a public type alias
typedef VisibleScope = _VisibleScopeImpl;

class _VisibleScopeImpl {
  const _VisibleScopeImpl();
}

class NonConstPoint {
  NonConstPoint();
}

void logValue(Object? value) {}

class Logger {
  void log(Object? value) {}
}

class Store<T> {}

class LooseStore<T extends int> {}

T pickTopLevel<T extends int>(T value) => value;

class Picker {
  T pick<T extends int>(T value) => value;
}

extension NarrowedExtension on num {
  void narrowed() {}
}

extension WidenedExtension on int {
  void widened() {}
}

typedef RemovedAlias = int Function();

typedef ChangedAlias = void Function(int);

class OldName {
  void a() {}
}

final class _PromotedImpl {
  void a() {}
}

typedef Promoted = _PromotedImpl;
''';

const _newSource = r'''
class Unrestricted {
  void a() {}
  void b() {}
  int field = 0;
  static int staticAdded = 0;
}

abstract interface class InterfaceClass {
  void a();
  void b();
}

final class FinalClass {
  void a() {}
  void b() {}
  int field = 0;
}

base class BaseClass {
  void a() {}
  void b() {}
}

abstract base class AbstractBaseClass {
  void a();
  void b() {}
}

mixin SomeMixin {
  void a() {}
  void b() {}
}

enum SomeEnum {
  x,
  y,
  z;

  void a() {}
  void b() {}
}

extension SomeExtension on String {
  void a() {}
  void b() {}
}

extension type SomeExtensionType(int value) {
  void a() {}
  void b() {}
}

sealed class SealedWithFinalSubtypes {
  bool get isFinal => true;
}

final class FinalSubtype extends SealedWithFinalSubtypes {}

sealed class SealedWithOpenSubtype {
  bool get isOpen => true;
}

class OpenSubtype extends SealedWithOpenSubtype {}

class GainsSetter {
  int get x => 0;
  set x(int value) {}
}

final class FinalGainsSetter {
  int get x => 0;
  set x(int value) {}
}

sealed class Shape {}

final class Circle extends Shape {}

final class Square extends Shape {}

final class Triangle extends Shape {}

abstract class WasSealed {}

final class WasSealedSubtype extends WasSealed {}

base class BecomesBase {}

interface class BecomesInterface {}

final class BecomesFinal {}

class WasFinal {}

base class FinalToBase {}

class WasMixinClass {}

mixin class BecomesMixinClass {}

abstract class BecomesAbstract {}

class NoLongerAbstract {}

class Host {}

mixin ConstrainedMixin on Host {}

class Overridable {
  void addOptional(int a, [int b = 0]) {}
  void widen(num a) {}
  void makeOptional([int a = 0]) {}
  int narrow() => 1;
  final int value = 1;
}

final class NotOverridable {
  void addOptional(int a, [int b = 0]) {}
  void widen(num a) {}
  void makeOptional([int a = 0]) {}
  int narrow() => 1;
  final int value = 1;
}

void addOptionalTopLevel(int a, [int b = 0]) {}

void widenTopLevel(num a) {}

int narrowTopLevel() => 1;

Object? fromDynamic() => 1;

int fromVoid() => 1;

void toVoid() {}

Never toNever() => throw UnsupportedError('never');

const int constNum = 1;

final int finalNum = 1;

int mutableNum = 1;

class ConstPoint {
  ConstPoint();
}

// private class that is part of the public API but can't be named
_HiddenScope hiddenScope() => _HiddenScope();

class _HiddenScope {
  _HiddenScope();
  int get value => 1;
  int get extra => 2;
}

// private class that can be named through a public type alias
typedef VisibleScope = _VisibleScopeImpl;

class _VisibleScopeImpl {
  _VisibleScopeImpl();
}

class NonConstPoint {
  const NonConstPoint();
}

void logValue<T>(T value) {}

class Logger {
  void log<T>(T value) {}
}

class Store<T extends num> {}

class LooseStore<T extends num> {}

T pickTopLevel<T extends num>(T value) => value;

class Picker {
  T pick<T extends num>(T value) => value;
}

extension NarrowedExtension on int {
  void narrowed() {}
}

extension WidenedExtension on num {
  void widened() {}
}

typedef AddedAlias = void Function();

typedef ChangedAlias = void Function(String);

class NewName {
  void a() {}
}

typedef OldName = NewName;

final class Promoted {
  void a() {}
}
''';
