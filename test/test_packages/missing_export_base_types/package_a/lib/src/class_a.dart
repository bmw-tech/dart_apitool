import 'class_b.dart';

class ClassA {
  /// Reads and writes the not exported [ClassB].
  ClassB classB;

  ClassA(this.classB);

  /// Has a private type in its signature.
  void configure(_Options options) {}
}

class _Options {}
