import 'dart:async';

abstract class Value {
  void added();
}

class _Base<T> {
  void consume(T value) {}
}

class Wrapper extends _Base<Value> {}

void accept(Wrapper value) {}

abstract class _Wide {
  num read();
  num get value;
  void write(int value);
  num generic<E extends num>(E value);
  num option({required int value});
  (num, {num value}) record();
  num Function(int) callback();
}

abstract class _Narrow<T> {
  T read();
  T get value;
  void write(num value);
  T generic<F extends num>(F value);
  T option({num value = 0, bool extra = false});
  (T, {T value}) record();
  T Function(num) callback();
}

abstract class Combined implements _Wide, _Narrow<double> {}

abstract class Reversed implements _Narrow<double>, _Wide {}

abstract class OwnOverride implements _Wide, _Narrow<int> {
  int read();
}

abstract class _Getter {
  int get split;
}

abstract class _Setter {
  set split(int value);
}

abstract class SplitField implements _Getter, _Setter {}

abstract class _FutureOrLoad {
  FutureOr<int> load();
  FutureOr<int?> loadNullable();
}

abstract class _FutureLoad {
  Future<int> load();
  Future<int?> loadNullable();
}

abstract class FutureOrFirst implements _FutureOrLoad, _FutureLoad {}

abstract class FutureFirst implements _FutureLoad, _FutureOrLoad {}

abstract class _NumPick {
  num pick<E extends num>(E value);
  Comparable<E> sortKey<E extends Comparable<E>>(E value);
}

abstract class _BoundPick {
  E pick<E extends num>(E value);
  E sortKey<E extends Comparable<E>>(E value);
}

abstract class NumPickFirst implements _NumPick, _BoundPick {}

abstract class BoundPickFirst implements _BoundPick, _NumPick {}

abstract class _NumRead {
  num readBound();
}

abstract class _TypeRead<T> {
  T readBound();
}

abstract class ClassBound<T extends int> implements _NumRead, _TypeRead<T> {}

abstract class _ObjectOrNullRead {
  Object? readAny<E>();
}

abstract class _UnboundedRead {
  E readAny<E>();
}

abstract class UnboundedFirst implements _ObjectOrNullRead, _UnboundedRead {}

abstract class UnboundedSecond implements _UnboundedRead, _ObjectOrNullRead {}
