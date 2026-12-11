sealed class AppException implements Exception {
  const AppException(this.message);
  final String message;

  @override
  String toString() => message;
}

final class NetworkException extends AppException {
  const NetworkException(super.message);
}

final class BackendDownException extends AppException {
  const BackendDownException([super.message = 'Backend tidak berjalan']);
}

final class ApiException extends AppException {
  const ApiException({
    required this.code,
    required String message,
    this.fields,
  }) : super(message);

  final String code;
  final Map<String, String>? fields;
}

final class NotFoundException extends AppException {
  const NotFoundException(super.message);
}

final class ValidationException extends AppException {
  const ValidationException(super.message, {this.fields});
  final Map<String, String>? fields;
}

final class UnknownException extends AppException {
  const UnknownException(super.message);
}
