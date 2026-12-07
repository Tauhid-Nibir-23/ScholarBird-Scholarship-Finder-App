/// Typed failure hierarchy shared across core, data, and presentation.

class AppException implements Exception {
  const AppException(this.message, {this.code, this.cause});

  final String message;
  final String? code;
  final Object? cause;

  @override
  String toString() => code == null ? message : '[$code] $message';
}

class AuthFailure extends AppException {
  const AuthFailure(super.message, {super.code, super.cause});
}

class PermissionFailure extends AppException {
  const PermissionFailure(super.message, {super.code, super.cause});
}

class NetworkFailure extends AppException {
  const NetworkFailure(super.message, {super.code, super.cause});
}

class ConfigurationFailure extends AppException {
  const ConfigurationFailure(super.message, {super.code, super.cause});
}

class ValidationFailure extends AppException {
  const ValidationFailure(super.message, {super.code, super.cause});
}
