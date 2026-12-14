import 'package:meta/meta.dart';

class Public {
  Public();

  @internal
  Public.internalConstructor();

  void visible() {}

  @internal
  void hidden() {}

  @internal
  int get hiddenField => 0;

  @internal
  _Helper helper() => _Helper();
}

/// Not referenced by the public API.
@internal
class InternalOnly {
  void member() {}
}

/// Internal, but still exposed through [makeReferenced].
@internal
class InternalReferenced {
  void member() {}
}

InternalReferenced makeReferenced() => InternalReferenced();

/// Private, only reachable through an `@internal` member.
class _Helper {
  void member() {}
}

@internal
void internalFunction() {}

@internal
typedef InternalAlias = int Function();
