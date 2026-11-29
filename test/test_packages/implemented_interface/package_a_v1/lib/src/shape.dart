abstract class _Named {
  String get name;

  void rename(String name);
}

abstract class Shape implements _Named {
  static Shape? parse(String value) => null;

  String get label => '';

  set label(Object? value) {}
}

abstract class Square extends Shape {}
