/// Shared core utilities, configuration, errors, and dependency injection for ScholarBird.
library scholarbird_core;

export 'config/app_config.dart';
export 'constants/firestore_collections.dart';
export 'dependency_injection/scholarbird_scope.dart';
export 'errors/app_exception.dart';
export 'network/network_status_monitor.dart';
export 'network/retry_helper.dart';
export 'utils/responsive_and_assets.dart';
