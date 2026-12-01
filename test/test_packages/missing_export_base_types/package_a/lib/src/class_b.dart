import 'duration.dart' as local;

/// Not exported and only reachable as a base type of [ClassB].
class ClassC {
  ClassE? get classE => null;
}

/// Not exported and only used by a member of the base type [ClassC].
class ClassE {}

/// Not exported and only used by a member [ClassB] inherits.
class ClassD {}

/// Private and only reachable through the constructor of [_PrivateBase].
class _PrivateArg {}

/// Private, so it can't be exported.
abstract class _PrivateBase implements ClassC {
  // ignore: unused_element_parameter
  _PrivateBase([_PrivateArg? arg]);

  void use(ClassD classD) {}
}

/// Not exported.
class ClassB extends _PrivateBase {
  local.Duration? localDuration;
}
