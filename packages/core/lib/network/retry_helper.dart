import 'dart:async';

/// Retry utility with exponential backoff and timeout guards for transient network calls.
class RetryHelper {
  const RetryHelper._();

  /// Returns true when [error] looks like a transient network, timeout, or quota failure.
  static bool isTransientError(Object error) {
    if (error is TimeoutException) return true;
    final lower = error.toString().toLowerCase();
    return lower.contains('timeout') ||
        lower.contains('timed out') ||
        lower.contains('deadline-exceeded') ||
        lower.contains('unavailable') ||
        lower.contains('socketexception') ||
        lower.contains('connection closed') ||
        lower.contains('failed host lookup') ||
        lower.contains('network') ||
        lower.contains('429') ||
        lower.contains('503') ||
        lower.contains('504');
  }

  static Future<T> run<T>(
    Future<T> Function() action, {
    int maxAttempts = 2,
    bool Function(Object error)? shouldRetry,
    Duration initialDelay = const Duration(milliseconds: 500),
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        return await action();
      } catch (err) {
        lastError = err;
        final retry = attempt < maxAttempts - 1 &&
            (shouldRetry == null || shouldRetry(err));
        if (!retry) rethrow;
        await Future<void>.delayed(initialDelay * (attempt + 1));
      }
    }
    throw lastError ?? StateError('RetryHelper failed without exception.');
  }

  /// Executes [action] with a per-attempt [timeout] and bounded backoff retries.
  static Future<T> runWithTimeout<T>(
    Future<T> Function() action, {
    Duration timeout = const Duration(seconds: 25),
    int maxAttempts = 2,
    bool Function(Object error)? shouldRetry,
    Duration initialDelay = const Duration(milliseconds: 500),
  }) {
    return run<T>(
      () => action().timeout(timeout),
      maxAttempts: maxAttempts,
      shouldRetry: shouldRetry ?? isTransientError,
      initialDelay: initialDelay,
    );
  }
}
