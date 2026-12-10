import 'dart:async';

import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../subscription/subscription_views.dart';

class AiAdvisorView extends StatefulWidget {
  const AiAdvisorView({super.key});

  @override
  State<AiAdvisorView> createState() => _AiAdvisorViewState();
}

class _AiAdvisorViewState extends State<AiAdvisorView> {
  List<ScholarshipRecommendation> _recommendations =
      const <ScholarshipRecommendation>[];
  bool _loading = false;
  String? _error;

  Future<void> _findMatches(UserProfile profile) async {
    final isPremium = SubscriptionScope.of(context).isPremium;
    if (!isPremium) {
      await PremiumGuard.promptUpgrade(
        context,
        feature: PremiumFeatureUi.aiRecommendations,
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final deps = ScholarBirdScope.of(context);
      final preferredCountry = profile.preferredStudyCountries.isNotEmpty
          ? profile.preferredStudyCountries.first
          : null;
      final page = await deps.scholarshipRepository.fetchPage(
        limit: 60,
        degree: profile.degree.isNotEmpty ? profile.degree : null,
        country: preferredCountry,
      );
      final scholarships = page.items.isNotEmpty
          ? page.items
          : (await deps.scholarshipRepository.fetchPage(limit: 60)).items;
      final results =
          await deps.aiRepository.recommendScholarships(profile, scholarships);
      if (mounted) {
        setState(() => _recommendations = results);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid;
    if (uid == null) {
      return const Center(child: Text('Please log in to use ScholarBird AI.'));
    }

    final isPremium = SubscriptionScope.of(context).isPremium;

    return StreamBuilder<UserProfile?>(
      stream: deps.userRepository.watchProfile(uid),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final profile = snap.data ?? UserProfile(uid: uid);

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.auto_awesome,
                      color: ScholarBirdColors.primary,
                    ),
                    title: const Text('AI Scholarship Recommendations',
                        style: AppText.title),
                    subtitle: Text(
                      profile.hasEnoughInformation
                          ? 'Profile ready (${profile.degree})'
                          : 'Add degree & preferred study countries in Profile first.',
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: _loading || !profile.hasEnoughInformation
                      ? null
                      : () => _findMatches(profile),
                  icon:
                      Icon(isPremium ? Icons.auto_awesome : Icons.lock_outline),
                  label: Text(
                    _loading
                        ? 'Finding matches…'
                        : isPremium
                            ? 'Find My Top Matches'
                            : 'Unlock AI Top Matches (Pro)',
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _aiEntryCard(
                      context,
                      icon: Icons.edit_document,
                      title: 'SOP Generator',
                      subtitle: 'Craft a scholarship-tailored SOP draft',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AiPromptWorkspaceView(
                            title: 'SOP Generator',
                            feature: PremiumFeatureUi.sopGenerator,
                            systemContext:
                                'Draft a compelling Statement of Purpose structured clearly in 4–5 paragraphs.',
                            hintText:
                                'Enter target university, programme, achievements, and career goals…',
                          ),
                        ),
                      ),
                    ),
                    _aiEntryCard(
                      context,
                      icon: Icons.analytics_outlined,
                      title: 'Profile Analysis',
                      subtitle: 'Assess readiness & missing documents',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AiPromptWorkspaceView(
                            title: 'AI Profile Analysis',
                            feature: PremiumFeatureUi.profileAnalysis,
                            systemContext:
                                'Analyze the applicant summary for international scholarship competitiveness, listing strengths, gaps, and next steps.',
                            hintText:
                                'Describe your CGPA, degree, research/work experience, and target countries…',
                          ),
                        ),
                      ),
                    ),
                    _aiEntryCard(
                      context,
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'AI Chat Assistant',
                      subtitle: 'Ask about scholarships, SOPs & visas',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const AiAssistantChatView(),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Card(
                    color: AppColors.dangerSoft,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            color: AppColors.danger,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(color: AppColors.danger),
                            ),
                          ),
                          TextButton.icon(
                            onPressed:
                                _loading ? null : () => _findMatches(profile),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (_recommendations.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const Text('Top Matches', style: AppText.title),
                  const SizedBox(height: 8),
                  ..._recommendations.map(
                    (rec) => Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        title: Text(rec.scholarshipName, style: AppText.title),
                        subtitle: Text(rec.reason),
                        trailing: Chip(label: Text(rec.matchProbability)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _aiEntryCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: 256,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: ScholarBirdColors.primary, size: 28),
                const SizedBox(height: 10),
                Text(title, style: AppText.title),
                const SizedBox(height: 4),
                Text(subtitle, style: AppText.subtitle),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AiAssistantChatView extends StatefulWidget {
  const AiAssistantChatView({super.key});

  @override
  State<AiAssistantChatView> createState() => _AiAssistantChatViewState();
}

class _AiAssistantChatViewState extends State<AiAssistantChatView> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _messages = <ChatMessage>[];

  StreamSubscription<UserProfile?>? _profileSub;
  StreamSubscription<List<UserDocumentRecord>>? _docsSub;
  StreamSubscription<List<ReferenceContact>>? _refsSub;

  UserProfile? _profile;
  List<UserDocumentRecord> _documents = const <UserDocumentRecord>[];
  List<ReferenceContact> _references = const <ReferenceContact>[];

  String? _boundUid;
  bool _loadingHistory = false;
  bool _sending = false;
  int _historyLoadEpoch = 0;

  ScholarBirdChatContext get _chatContext => ScholarBirdChatContext.fromDomain(
        profile: _profile,
        documents: _documents,
        references: _references,
      );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final deps = ScholarBirdScope.of(context);
    final uid = deps.authRepository.currentUser?.uid ?? '';
    if (_boundUid != uid) {
      _bindUser(deps, uid);
    }
  }

  @override
  void dispose() {
    _cancelContextSubscriptions();
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _cancelContextSubscriptions() {
    _profileSub?.cancel();
    _docsSub?.cancel();
    _refsSub?.cancel();
    _profileSub = null;
    _docsSub = null;
    _refsSub = null;
  }

  void _bindUser(ScholarBirdDependencies deps, String uid) {
    _boundUid = uid;
    _cancelContextSubscriptions();
    _profile = null;
    _documents = const <UserDocumentRecord>[];
    _references = const <ReferenceContact>[];

    if (uid.isNotEmpty) {
      _profileSub = deps.userRepository.watchProfile(uid).listen(
        (profile) {
          if (!mounted) return;
          setState(() => _profile = profile);
        },
        onError: (_) {},
      );
      final docRepo = deps.documentRepository;
      if (docRepo != null) {
        _docsSub = docRepo.watchDocuments(uid).listen(
          (docs) {
            if (!mounted) return;
            setState(() => _documents = docs);
          },
          onError: (_) {},
        );
      }
      _refsSub = deps.knowledgeRepository.watchAcademicReferences(uid).listen(
        (refs) {
          if (!mounted) return;
          setState(() => _references = refs);
        },
        onError: (_) {},
      );
    }

    _loadHistory(deps, uid);
  }

  Future<void> _loadHistory(ScholarBirdDependencies deps, String uid) async {
    final store = deps.chatHistoryStore;
    final epoch = ++_historyLoadEpoch;
    if (store == null || uid.isEmpty) {
      setState(() {
        _messages.clear();
        _loadingHistory = false;
      });
      return;
    }

    setState(() => _loadingHistory = true);
    try {
      final restored = await store.load(uid);
      if (!mounted || epoch != _historyLoadEpoch) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(restored);
        _loadingHistory = false;
      });
      _scrollToBottom();
    } catch (_) {
      if (!mounted || epoch != _historyLoadEpoch) return;
      setState(() => _loadingHistory = false);
    }
  }

  Future<void> _persistHistory(
    ScholarBirdDependencies deps,
    String uid,
  ) async {
    final store = deps.chatHistoryStore;
    if (store == null || uid.isEmpty) return;
    try {
      await store.save(uid, List<ChatMessage>.unmodifiable(_messages));
    } catch (_) {
      // Ignore non-fatal local persistence errors so active chat continues.
    }
  }

  Future<void> _confirmClearHistory() async {
    if (_sending || _messages.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear chat history?'),
        content: const Text(
          'This removes your saved ScholarBird AI conversation on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final deps = ScholarBirdScope.of(context);
    final uid = _boundUid ?? '';
    setState(() => _messages.clear());
    if (uid.isNotEmpty) {
      try {
        await deps.chatHistoryStore?.clear(uid);
      } catch (_) {}
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send({String? presetText}) async {
    final text = (presetText ?? _ctrl.text).trim();
    if (text.isEmpty || _sending) return;
    if (presetText == null) {
      _ctrl.clear();
    }

    final deps = ScholarBirdScope.of(context);
    final uid = _boundUid ?? '';
    final historySnapshot = List<ChatMessage>.unmodifiable(_messages);
    final chatService = ScholarBirdChatService(aiRepository: deps.aiRepository);

    final now = DateTime.now();
    final assistantMsgId = '${now.microsecondsSinceEpoch}_a';
    var assistantInserted = false;
    final buffer = StringBuffer();

    setState(() {
      _messages.add(ChatMessage(
        id: '${now.microsecondsSinceEpoch}_u',
        role: ChatRole.user,
        content: text,
        createdAt: now,
      ));
      _sending = true;
    });
    _scrollToBottom();
    await _persistHistory(deps, uid);

    try {
      await for (final chunk in chatService.streamReply(
        context: _chatContext,
        history: historySnapshot,
        userMessage: text,
      )) {
        if (!mounted) return;
        buffer.write(chunk);
        final streamedText = buffer.toString();
        if (streamedText.isEmpty) continue;
        setState(() {
          if (!assistantInserted) {
            assistantInserted = true;
            _messages.add(ChatMessage(
              id: assistantMsgId,
              role: ChatRole.assistant,
              content: streamedText,
              createdAt: DateTime.now(),
            ));
          } else {
            final idx = _messages.indexWhere((m) => m.id == assistantMsgId);
            if (idx != -1) {
              _messages[idx] = _messages[idx].copyWith(content: streamedText);
            }
          }
        });
        _scrollToBottom();
      }

      if (!assistantInserted || buffer.toString().trim().isEmpty) {
        throw const AppException('Gemini returned an empty response.');
      }
      await _persistHistory(deps, uid);
    } catch (e) {
      if (mounted) {
        setState(() {
          if (assistantInserted) {
            _messages.removeWhere((m) => m.id == assistantMsgId);
          }
          _messages.add(ChatMessage(
            id: '${DateTime.now().microsecondsSinceEpoch}_s',
            role: ChatRole.system,
            content: 'Unable to answer right now: $e',
            createdAt: DateTime.now(),
          ));
        });
        _scrollToBottom();
      }
      await _persistHistory(deps, uid);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contextSummary = _chatContext.summary();
    return Scaffold(
      appBar: AppBar(
        title: const Text('ScholarBird AI Chat'),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Clear chat',
              onPressed: _sending ? null : _confirmClearHistory,
            ),
        ],
      ),
      body: PremiumGuard(
        feature: PremiumFeatureUi.aiChatAssistant,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(
              children: [
                if (_boundUid != null && _boundUid!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: ScholarBirdColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: ScholarBirdColors.border),
                        ),
                        child: Text(
                          'Context: $contextSummary',
                          style: AppText.caption,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: _loadingHistory
                      ? const Center(child: CircularProgressIndicator())
                      : _messages.isEmpty
                          ? _EmptyChatStarter(
                              onSelectSuggestion: (s) => _send(presetText: s),
                            )
                          : ListView.builder(
                              controller: _scrollCtrl,
                              padding: const EdgeInsets.all(16),
                              itemCount: _messages.length,
                              itemBuilder: (_, idx) {
                                final m = _messages[idx];
                                final isUser = m.role == ChatRole.user;
                                final isSystem = m.role == ChatRole.system;
                                return Align(
                                  alignment: isUser
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.all(12),
                                    constraints:
                                        const BoxConstraints(maxWidth: 540),
                                    decoration: BoxDecoration(
                                      color: isUser
                                          ? ScholarBirdColors.primary
                                          : (isSystem
                                              ? AppColors.dangerSoft
                                              : Colors.white),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: isSystem
                                            ? AppColors.danger
                                                .withValues(alpha: 0.35)
                                            : ScholarBirdColors.border,
                                      ),
                                    ),
                                    child: SelectableText(
                                      m.content,
                                      style: TextStyle(
                                        color: isUser
                                            ? Colors.white
                                            : (isSystem
                                                ? AppColors.danger
                                                : ScholarBirdColors.ink),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                ),
                if (_sending) const LinearProgressIndicator(),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          enabled: !_sending,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: 'Ask ScholarBird AI…',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.send),
                        onPressed: _sending ? null : _send,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyChatStarter extends StatelessWidget {
  const _EmptyChatStarter({required this.onSelectSuggestion});

  final ValueChanged<String> onSelectSuggestion;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 16),
        Center(
          child: CircleAvatar(
            radius: 26,
            backgroundColor: ScholarBirdColors.primarySoft,
            child: Icon(
              Icons.auto_awesome_rounded,
              color: ScholarBirdColors.primary,
              size: 28,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Scholarship & Application Copilot',
          style: AppText.title,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        const Text(
          'Ask about scholarships, SOPs, CVs, IELTS waivers, deadlines, or missing application documents.',
          style: AppText.subtitle,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: kScholarBirdChatStarterSuggestions
              .map(
                (suggestion) => ActionChip(
                  label: Text(suggestion),
                  onPressed: () => onSelectSuggestion(suggestion),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

class AiPromptWorkspaceView extends StatefulWidget {
  const AiPromptWorkspaceView({
    super.key,
    required this.title,
    required this.feature,
    required this.systemContext,
    required this.hintText,
  });

  final String title;
  final PremiumFeatureUi feature;
  final String systemContext;
  final String hintText;

  @override
  State<AiPromptWorkspaceView> createState() => _AiPromptWorkspaceViewState();
}

class _AiPromptWorkspaceViewState extends State<AiPromptWorkspaceView> {
  final _ctrl = TextEditingController();
  String _output = '';
  bool _loading = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final input = _ctrl.text.trim();
    if (input.isEmpty) return;
    setState(() => _loading = true);
    try {
      final res = await ScholarBirdScope.of(context)
          .aiRepository
          .generateRaw('${widget.systemContext}\n\nUSER INPUT:\n$input');
      if (mounted) setState(() => _output = res);
    } catch (e) {
      if (mounted) setState(() => _output = 'Error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: PremiumGuard(
        feature: widget.feature,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                TextField(
                  controller: _ctrl,
                  maxLines: 5,
                  decoration: InputDecoration(hintText: widget.hintText),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _loading ? null : _generate,
                  child: Text(_loading ? 'Generating…' : 'Generate'),
                ),
                if (_output.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: SelectableText(_output, style: AppText.body),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
