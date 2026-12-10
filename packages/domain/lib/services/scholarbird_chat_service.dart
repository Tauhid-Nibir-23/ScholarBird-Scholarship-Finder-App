import '../entities/ai_hub.dart';
import '../repositories/repositories.dart';
import 'ai_chat_prompt_service.dart';

/// Stateless modular AI chat orchestrator restoring the legacy `ChatService`
/// workflow cleanly in the domain layer.
///
/// Builds the system prompt + structured applicant context + latest 12
/// non-system conversation turns and streams responses through [AiRepository].
class ScholarBirdChatService {
  const ScholarBirdChatService({required AiRepository aiRepository})
      : _aiRepository = aiRepository;

  final AiRepository _aiRepository;

  /// Streams the assistant reply for [userMessage] grounded in [context] and
  /// trailing conversation [history] (up to 12 turns).
  Stream<String> streamReply({
    required ScholarBirdChatContext context,
    required List<ChatMessage> history,
    required String userMessage,
  }) {
    final trimmedMessage = userMessage.trim();
    if (trimmedMessage.isEmpty) {
      return const Stream<String>.empty();
    }

    final prompt = buildScholarBirdChatPrompt(
      context: context,
      history: history,
      userMessage: trimmedMessage,
    );

    final repo = _aiRepository;
    if (repo is SystemPromptAiRepository) {
      return (repo as SystemPromptAiRepository).generateRawStreamWithSystem(
        prompt,
        systemInstruction: buildScholarBirdChatSystemPrompt(context),
      );
    }
    return repo.generateRawStream(prompt);
  }
}
