class Container<E> {
  E? get first => null;

  void add(E element) {}
}

class IntContainer extends Container<int> {
  @override
  void add(int value) {}
}

class Transformer<E> {
  E? get maybe => null;

  E convert<T>(E element, T other) => element;
}

/// Binds `E` to a type parameter named like the one of `convert`.
class Relay<T> extends Transformer<T> {}

class DynamicTransformer extends Transformer<dynamic> {}

abstract class Ordered<T> implements Comparable<T> {}

abstract class _Base<T> extends Ordered<T> {}

/// Has the super types of a private base class.
abstract class Version extends _Base<int> {}
