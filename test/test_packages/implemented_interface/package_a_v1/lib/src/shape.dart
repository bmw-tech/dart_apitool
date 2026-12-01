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

abstract class Executor {
  void execute();
}

/// Passed into the API, so consumers may implement it.
abstract class Database implements Executor {}

void close(Database database) {}
