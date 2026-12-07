import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists per-user ScholarBird AI Chat history in `SharedPreferences`
/// under the legacy key convention `scholarbird_ai_chat:{uid}`.
class LocalChatHistoryStore implements ChatHistoryStore {
  LocalChatHistoryStore({SharedPreferences? prefs}) : _prefs = prefs;

  static const String keyPrefix = 'scholarbird_ai_chat:';
  static const int maxStoredMessages = 200;

  final SharedPreferences? _prefs;

  static String storageKeyForUid(String uid) {
    final trimmed = uid.trim();
    if (trimmed.isEmpty) return '${keyPrefix}anonymous';
    final sanitized = trimmed.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return '$keyPrefix$sanitized';
  }

  Future<SharedPreferences> _resolvePrefs() async =>
      _prefs ?? await SharedPreferences.getInstance();

  Future<List<ChatMessage>> load(String uid) async {
    final prefs = await _resolvePrefs();
    final raw = prefs.getString(storageKeyForUid(uid));
    return ChatMessage.decodeList(raw);
  }

  Future<void> save(String uid, List<ChatMessage> messages) async {
    final prefs = await _resolvePrefs();
    final capped = messages.length > maxStoredMessages
        ? messages.sublist(messages.length - maxStoredMessages)
        : messages;
    await prefs.setString(
      storageKeyForUid(uid),
      ChatMessage.encodeList(capped),
    );
  }

  Future<void> clear(String uid) async {
    final prefs = await _resolvePrefs();
    await prefs.remove(storageKeyForUid(uid));
  }
}
