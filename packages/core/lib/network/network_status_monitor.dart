import 'package:flutter/foundation.dart';

/// Tracks observed online/offline transport state without platform-specific
/// plugins so Web, Android, and Desktop report consistent connectivity cues.
class NetworkStatusSnapshot {
  const NetworkStatusSnapshot({
    this.isOnline = true,
    this.lastUpdatedAt,
    this.lastErrorMessage,
  });

  final bool isOnline;
  final DateTime? lastUpdatedAt;
  final String? lastErrorMessage;

  NetworkStatusSnapshot copyWith({
    bool? isOnline,
    DateTime? lastUpdatedAt,
    String? lastErrorMessage,
    bool clearError = false,
  }) {
    return NetworkStatusSnapshot(
      isOnline: isOnline ?? this.isOnline,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
      lastErrorMessage:
          clearError ? null : (lastErrorMessage ?? this.lastErrorMessage),
    );
  }
}

/// Shared observable network-state monitor updated when repository calls succeed
/// or encounter transient offline/timeout failures.
class NetworkStatusMonitor extends ValueNotifier<NetworkStatusSnapshot> {
  NetworkStatusMonitor() : super(const NetworkStatusSnapshot());

  static final NetworkStatusMonitor shared = NetworkStatusMonitor();

  bool get isOnline => value.isOnline;

  void markOnline() {
    value = value.copyWith(
      isOnline: true,
      lastUpdatedAt: DateTime.now().toUtc(),
      clearError: true,
    );
  }

  void markOffline([Object? error]) {
    value = value.copyWith(
      isOnline: false,
      lastUpdatedAt: DateTime.now().toUtc(),
      lastErrorMessage: error?.toString(),
    );
  }
}
