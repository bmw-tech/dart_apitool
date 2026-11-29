abstract class Built<V, B> {}

abstract class SpecBuilder {
  String? name;
}

class Spec implements Built<Spec, SpecBuilder> {
  /// Passes a [SpecBuilder] to [updates], so consumers don't implement it.
  Spec(void Function(SpecBuilder builder) updates);

  /// Takes a [Spec], which makes its base types inputs as well.
  void merge(Spec other) {}
}
