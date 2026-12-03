import 'package:meta/meta.dart';

class Public {
  void visible() {}

  @internal
  void hidden() {}
}
