/// Not exported and only reachable as a base type of [ClassB].
class ClassC {}

/// Private, so it can't be exported.
abstract class _PrivateBase implements ClassC {}

/// Not exported.
class ClassB extends _PrivateBase {}
