/// Not exported and only reachable as a base type of [ClassB].
class ClassC {}

/// Private and only reachable through the constructor of [_PrivateBase].
class _PrivateArg {}

/// Private, so it can't be exported.
abstract class _PrivateBase implements ClassC {
  // ignore: unused_element_parameter
  _PrivateBase([_PrivateArg? arg]);
}

/// Not exported.
class ClassB extends _PrivateBase {}
