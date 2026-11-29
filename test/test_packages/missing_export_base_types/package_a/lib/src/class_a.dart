import 'class_b.dart';

class ClassA {
  /// Reads and writes the not exported [ClassB].
  ClassB classB;

  ClassA(this.classB);
}
