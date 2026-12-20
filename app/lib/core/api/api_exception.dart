/// A failed call to the Friend Tracker API.
class ApiException implements Exception {
  const ApiException({required this.statusCode, required this.message})
      : isNetworkError = false;

  /// The server could not be reached, or did not answer in time.
  const ApiException.network([this.message = 'network error'])
      : statusCode = null,
        isNetworkError = true;

  /// The HTTP status, or null when no answer came back.
  final int? statusCode;

  /// The server's `error` field, or a short description.
  final String message;

  final bool isNetworkError;

  @override
  String toString() => 'ApiException(${statusCode ?? 'network'}): $message';
}
