import 'class_b.dart';

class ClassA {
  /// Reads and writes the not exported [ClassB].
  ClassB classB;

  ClassA(this.classB);

  /// Has a private type in its signature.
  void configure(_Options options) {}

  /// Uses `Duration` of `dart:core`, not the one of this package.
  Duration get timeout => Duration.zero;
}

class _Options {}
