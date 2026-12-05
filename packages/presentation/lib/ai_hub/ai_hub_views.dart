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
  final _messages = <ChatMessage>[];
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending) return;
    _ctrl.clear();
    setState(() {
      _messages.add(ChatMessage(
        id: '${DateTime.now().microsecondsSinceEpoch}_u',
        role: ChatRole.user,
        content: text,
        createdAt: DateTime.now(),
      ));
      _sending = true;
    });

    try {
      final reply = await ScholarBirdScope.of(context)
          .aiRepository
          .generateRaw('ScholarBird student question:\n$text');
      if (mounted) {
        setState(() {
          _messages.add(ChatMessage(
            id: '${DateTime.now().microsecondsSinceEpoch}_a',
            role: ChatRole.assistant,
            content: reply,
            createdAt: DateTime.now(),
          ));
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.add(ChatMessage(
            id: '${DateTime.now().microsecondsSinceEpoch}_s',
            role: ChatRole.system,
            content: 'Unable to answer right now: $e',
            createdAt: DateTime.now(),
          ));
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ScholarBird AI Chat')),
      body: PremiumGuard(
        feature: PremiumFeatureUi.aiChatAssistant,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Column(
              children: [
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (_, idx) {
                      final m = _messages[idx];
                      final isUser = m.role == ChatRole.user;
                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          constraints: const BoxConstraints(maxWidth: 540),
                          decoration: BoxDecoration(
                            color: isUser
                                ? ScholarBirdColors.primary
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: ScholarBirdColors.border),
                          ),
                          child: Text(
                            m.content,
                            style: TextStyle(
                              color:
                                  isUser ? Colors.white : ScholarBirdColors.ink,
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
