/// Data models, remote datasources, platform adapters, and repositories for ScholarBird.
library scholarbird_data;

export 'cache/local_chat_history_store.dart';
export 'cache/scholarship_local_cache.dart';
export 'data/bundled_faculty_references.dart';
export 'datasources/functions_transport.dart';
export 'datasources/linux_rest_backend.dart';
export 'mappers/firestore_mappers.dart';
export 'repositories/cloud_ai_repository.dart';
export 'repositories/firebase_auth_and_user_repository.dart';
export 'repositories/firebase_community_mentor_knowledge_repository.dart';
export 'repositories/firebase_monetization_repository.dart';
export 'repositories/firebase_notification_and_document_repository.dart';
export 'repositories/firebase_scholarship_and_application_repository.dart';
export 'repositories/firebase_subscription_repository.dart';
export 'repositories/http_scholarship_thumbnail_resolver.dart';
export 'scholarbird_dependencies_factory.dart';
export 'services/pdf_export_service.dart';
export 'services/private_document_storage_service.dart';
