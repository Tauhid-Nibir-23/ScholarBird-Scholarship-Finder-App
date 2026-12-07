import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';
import 'package:url_launcher/url_launcher.dart';

import '../auth/auth_views.dart';
import '../mentor/mentor_views.dart';
import '../subscription/assistance_views.dart';
import '../subscription/subscription_views.dart';

/// Circular user profile avatar loading Supabase/network photo URLs cleanly
/// and falling back to crisp initials when no image is available.
class UserProfileAvatar extends StatelessWidget {
  const UserProfileAvatar({
    super.key,
    required this.name,
    this.uid = '',
    this.photoUrl = '',
    this.size = 64,
    this.borderColor,
  });

  final String name;
  final String uid;
  final String photoUrl;
  final double size;
  final Color? borderColor;

  String get _initials {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'SB';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  String get _effectiveUrl {
    final raw = photoUrl.trim();
    if (raw.isNotEmpty) {
      if (raw.startsWith('http://') ||
          raw.startsWith('https://') ||
          raw.startsWith('data:')) {
        return raw;
      }
      var clean = raw.replaceFirst(RegExp(r'^/+'), '');
      const prefix = '${SupabaseConfig.profileImagesBucket}/';
      if (clean.startsWith(prefix)) {
        clean = clean.substring(prefix.length);
      }
      if (clean.isNotEmpty) {
        return '${SupabaseConfig.url}/storage/v1/object/public/${SupabaseConfig.profileImagesBucket}/$clean';
      }
    }
    final cleanUid = uid.trim();
    if (cleanUid.isNotEmpty) {
      return '${SupabaseConfig.url}/storage/v1/object/public/${SupabaseConfig.profileImagesBucket}/${Uri.encodeComponent(cleanUid)}.jpg';
    }
    return '';
  }

  Widget _buildInitialsFallback() => DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [ScholarBirdColors.primary, ScholarBirdColors.primaryDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Text(
            _initials,
            style: TextStyle(
              color: Colors.white,
              fontSize: (size * 0.34).clamp(10.0, 28.0),
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final url = _effectiveUrl;
    final outline = borderColor ?? ScholarBirdColors.primarySoft;

    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size >= 40 ? 2 : 1.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: outline, width: size >= 40 ? 2 : 1.5),
        color: Colors.white,
      ),
      child: ClipOval(
        child: url.isEmpty
            ? _buildInitialsFallback()
            : Image.network(
                url,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildInitialsFallback(),
              ),
      ),
    );
  }
}

/// Non-blocking cross-platform email verification prompt allowing students to
/// resend confirmation emails and refresh verification status safely.
class EmailVerificationBanner extends StatefulWidget {
  const EmailVerificationBanner({
    super.key,
    required this.email,
    this.onRefreshVerified,
  });

  final String email;
  final VoidCallback? onRefreshVerified;

  @override
  State<EmailVerificationBanner> createState() =>
      _EmailVerificationBannerState();
}

class _EmailVerificationBannerState extends State<EmailVerificationBanner> {
  bool _busy = false;
  bool _verified = false;

  Future<void> _resend() async {
    setState(() => _busy = true);
    try {
      await ScholarBirdScope.of(context).authRepository.sendEmailVerification();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Verification email sent to ${widget.email}.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not send verification email: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshStatus() async {
    setState(() => _busy = true);
    try {
      final refreshed =
          await ScholarBirdScope.of(context).authRepository.reloadCurrentUser();
      if (!mounted) return;
      if (refreshed?.emailVerified == true) {
        setState(() => _verified = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Email verified!')),
        );
        widget.onRefreshVerified?.call();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Email is still unverified. Check your inbox.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_verified) return const SizedBox.shrink();
    return Card(
      color: AppColors.warningSoft,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.mark_email_unread_outlined,
                color: AppColors.warning),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Verify your email address', style: AppText.label),
                  Text(
                    'Check ${widget.email.isEmpty ? 'your inbox' : widget.email} to confirm your account.',
                    style: AppText.caption,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: _busy ? null : _resend,
              child: const Text('Resend'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : _refreshStatus,
              child: const Text('I Verified'),
            ),
          ],
        ),
      ),
    );
  }
}

class StudentProfileView extends StatelessWidget {
  const StudentProfileView({
    super.key,
    required this.onSignedOut,
    this.topBanner,
    this.extraActions = const <Widget>[],
  });

  final VoidCallback onSignedOut;
  final Widget? topBanner;
  final List<Widget> extraActions;

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    final authUser = deps.authRepository.currentUser;
    final uid = authUser?.uid;
    if (uid == null) {
      return const Center(child: Text('Sign in to view your profile.'));
    }

    return StreamBuilder<UserProfile?>(
      stream: deps.userRepository.watchProfile(uid),
      builder: (context, snap) {
        final profile = snap.data ?? UserProfile(uid: uid);
        final pct = (profile.completenessScore * 100).round();
        final displayName = profile.name.trim().isNotEmpty
            ? profile.name
            : (authUser?.displayName.trim().isNotEmpty == true
                ? authUser!.displayName
                : 'ScholarBird Student');
        final effectivePhoto = profile.photoUrl.trim().isNotEmpty
            ? profile.photoUrl.trim()
            : (authUser?.photoUrl.trim() ?? '');
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (topBanner != null) ...[
                  topBanner!,
                  const SizedBox(height: 12),
                ] else if (authUser != null &&
                    !authUser.emailVerified &&
                    authUser.email.trim().isNotEmpty) ...[
                  EmailVerificationBanner(email: authUser.email),
                  const SizedBox(height: 12),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        UserProfileAvatar(
                          uid: uid,
                          name: displayName,
                          photoUrl: effectivePhoto,
                          size: 68,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(displayName, style: AppText.title),
                              Text(
                                profile.email.isNotEmpty
                                    ? profile.email
                                    : (authUser?.email ?? ''),
                                style: AppText.subtitle,
                              ),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(
                                value: profile.completenessScore,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Profile completeness: $pct%',
                                style: AppText.caption,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Column(
                    children: [
                      for (final tile in extraActions) ...[
                        tile,
                        const Divider(height: 1),
                      ],
                      ListTile(
                        leading: const Icon(Icons.workspace_premium_outlined),
                        title: const Text('Subscription & Payments'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ManageSubscriptionView(),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.support_outlined),
                        title: const Text('Application Assistance Services'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const AssistanceRequestsView(),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.library_books_outlined),
                        title: const Text('Reference Resources Library'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ReferenceResourcesView(),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.auto_stories_outlined),
                        title: const Text('Scholarship Journey Stories'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const JourneyListView(),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.account_balance_outlined),
                        title: const Text('Reference Point (Faculty Contacts)'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const FacultyReferencePointView(),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.picture_as_pdf_outlined),
                        title: const Text('Download User Guide (PDF)'),
                        subtitle: const Text('Learn how to use ScholarBird'),
                        trailing: const Icon(Icons.download_outlined),
                        onTap: () async {
                          try {
                            final data = await rootBundle.load(
                              ScholarBirdAssets.path(
                                'assets/pdfs/ScholarBird-User-Guide.pdf',
                              ),
                            );
                            await Printing.sharePdf(
                              bytes: data.buffer.asUint8List(),
                              filename: 'ScholarBird-User-Guide.pdf',
                            );
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Unable to load the User Guide PDF.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.explore_outlined),
                        title: const Text('App Tour & Onboarding'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => OnboardingView(
                              onFinished: () => Navigator.of(context).pop(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () async {
                    await deps.authRepository.signOut();
                    onSignedOut();
                  },
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign Out'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class JourneyListView extends StatelessWidget {
  const JourneyListView({super.key});

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Scholarship Journeys')),
      body: StreamBuilder<List<JourneyPost>>(
        stream: deps.knowledgeRepository.watchJourneyPosts(),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final posts = snap.data ?? const <JourneyPost>[];
          if (posts.isEmpty) {
            return const Center(
                child: Text('No journey stories published yet.'));
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: posts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final p = posts[idx];
                  return Card(
                    child: ListTile(
                      title: Text(p.title, style: AppText.title),
                      subtitle:
                          Text('${p.author} · ${p.readTime}\n${p.subtitle}'),
                      isThreeLine: true,
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class ReferenceResourcesView extends StatelessWidget {
  const ReferenceResourcesView({super.key});

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Reference Resources')),
      body: StreamBuilder<List<ReferenceResource>>(
        stream: deps.knowledgeRepository.watchReferenceResources(),
        builder: (_, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final resources = snap.data ?? const <ReferenceResource>[];
          if (resources.isEmpty) {
            return const Center(child: Text('No reference documents yet.'));
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: resources.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final r = resources[idx];
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.picture_as_pdf_outlined,
                          color: ScholarBirdColors.primary),
                      title: Text(r.title, style: AppText.title),
                      subtitle: Text('${r.category} · ${r.description}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.open_in_new),
                        onPressed: () {
                          final uri = Uri.tryParse(r.downloadUrl);
                          if (uri != null) launchUrl(uri);
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
