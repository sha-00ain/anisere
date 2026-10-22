/// Error with a message that is safe to show to the user.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class MissingApiKeyException extends ApiException {
  MissingApiKeyException(String service)
      : super('$service API key is missing. Add it as a build secret (see README).');
}

/// Converts any error into a short, user-facing message.
String describeError(Object error) {
  if (error is ApiException) {
    return error.message;
  }
  return 'Something went wrong. Please try again.';
}
