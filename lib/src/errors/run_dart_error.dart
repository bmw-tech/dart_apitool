/// Error that gets thrown when executing Dart runs into an error
class RunDartError extends Error {
  /// The error message
  final String message;

  /// The exit code of the failed Dart or Flutter process, if it ran.
  final int? exitCode;

  /// Creates a new [RunDartError] with the given [message]
  RunDartError(this.message, {this.exitCode});

  @override
  String toString() {
    return message;
  }
}
