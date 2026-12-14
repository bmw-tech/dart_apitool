import 'package:meta/meta.dart';

class Public {
  Public();

  @internal
  Public.internalConstructor(int value);

  void visible() {}

  @internal
  void hidden(int value) {}

  @internal
  String get hiddenField => '';
}

/// Not referenced by the public API.
@internal
class InternalOnly {}

/// Internal, but still exposed through [makeReferenced].
@internal
class InternalReferenced {}

InternalReferenced makeReferenced() => InternalReferenced();
