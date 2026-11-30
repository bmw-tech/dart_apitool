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
