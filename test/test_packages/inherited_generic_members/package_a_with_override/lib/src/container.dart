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
