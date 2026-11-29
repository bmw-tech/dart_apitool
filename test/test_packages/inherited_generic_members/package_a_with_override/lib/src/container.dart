class Container<E> {
  E? get first => null;

  void add(E element) {}
}

class IntContainer extends Container<int> {
  @override
  void add(int value) {}
}
