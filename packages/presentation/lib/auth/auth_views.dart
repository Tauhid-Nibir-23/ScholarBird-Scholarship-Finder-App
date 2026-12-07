import 'package:flutter/material.dart';
import 'package:scholarbird_core/scholarbird_core.dart';
import 'package:scholarbird_design_system/scholarbird_design_system.dart';
import 'package:scholarbird_domain/scholarbird_domain.dart';

import '../admin/admin_console_view.dart';
import '../moderator/moderator_workspace_view.dart';

/// Shared authentication screens decoupled from Firebase/Supabase SDKs.

typedef RoleAuthenticatedCallback = void Function(
  BuildContext context,
  UserRole role,
);

class LoginView extends StatefulWidget {
  const LoginView({
    super.key,
    required this.onAuthenticated,
    this.onNavigateToSignUp,
  });

  final RoleAuthenticatedCallback onAuthenticated;
  final VoidCallback? onNavigateToSignUp;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  UserRole? _selectedRole;
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final chosenRole = _selectedRole ?? UserRole.student;
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please enter email and password.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final deps = ScholarBirdScope.of(context);
      final user = await deps.authRepository.signInWithEmail(
        email: email,
        password: password,
      );
      final profile = await deps.userRepository.fetchProfile(user.uid);
      if (profile != null && (profile.suspended || profile.isBanned)) {
        await deps.authRepository.signOut();
        setState(
          () => _error =
              'This account has been suspended. Please contact ScholarBird support.',
        );
        return;
      }
      final actualRole =
          profile?.role ?? await deps.userRepository.resolveRole(user.uid);
      if (actualRole != chosenRole) {
        await deps.authRepository.signOut();
        setState(
          () => _error =
              'This account is not registered as a ${chosenRole.label}.',
        );
        return;
      }
      if (!mounted) return;
      widget.onAuthenticated(context, actualRole);
    } catch (e) {
      if (mounted) setState(() => _error = _friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _friendlyAuthError(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('invalid-credential') ||
        msg.contains('wrong-password') ||
        msg.contains('user-not-found') ||
        msg.contains('invalid_login_credentials')) {
      return 'Invalid email or password. Please check your credentials and try again.';
    }
    if (msg.contains('too-many-requests')) {
      return 'Too many login attempts. Please wait a moment and try again.';
    }
    if (msg.contains('network-request-failed')) {
      return 'Network error while signing in. Check your connection and retry.';
    }
    return error.toString();
  }

  Future<void> _resetPassword() async {
    final email = await showDialog<String>(
      context: context,
      builder: (_) => _ResetPasswordDialog(
        initialEmail: _emailCtrl.text.trim(),
      ),
    );
    if (email == null || email.isEmpty || !mounted) return;
    try {
      await ScholarBirdScope.of(context)
          .authRepository
          .sendPasswordResetEmail(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Password reset email sent.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send password reset email: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ScholarBirdColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: ScholarBirdLogo(size: 76)),
                  const SizedBox(height: 16),
                  const Text(
                    'ScholarBird',
                    textAlign: TextAlign.center,
                    style: AppText.display,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Fly Towards Your Future',
                    textAlign: TextAlign.center,
                    style: AppText.subtitle,
                  ),
                  const SizedBox(height: 28),
                  if (_selectedRole == null) ...[
                    _roleCard(
                      icon: Icons.school_outlined,
                      title: 'Student',
                      subtitle: 'Discover scholarships and track applications',
                      role: UserRole.student,
                    ),
                    const SizedBox(height: 12),
                    _roleCard(
                      icon: Icons.shield_outlined,
                      title: 'Moderator',
                      subtitle: 'Review community posts and reports',
                      role: UserRole.moderator,
                    ),
                    const SizedBox(height: 12),
                    _roleCard(
                      icon: Icons.admin_panel_settings_outlined,
                      title: 'Admin',
                      subtitle: 'Administrator access',
                      role: UserRole.admin,
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => OnboardingView(
                            onFinished: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.explore_outlined, size: 18),
                      label: const Text('Explore ScholarBird Features'),
                    ),
                  ] else ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                IconButton(
                                  tooltip: 'Back to role selection',
                                  icon: const Icon(Icons.arrow_back_rounded),
                                  onPressed: () => setState(() {
                                    _selectedRole = null;
                                    _error = null;
                                  }),
                                ),
                                Expanded(
                                  child: Text(
                                    '${_selectedRole!.label} Sign In',
                                    style: AppText.title,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Email Address',
                                prefixIcon: Icon(Icons.mail_outline),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _passwordCtrl,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline),
                                suffixIcon: IconButton(
                                  tooltip: _obscure
                                      ? 'Show password'
                                      : 'Hide password',
                                  icon: Icon(_obscure
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined),
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _resetPassword,
                                child: const Text('Forgot Password?'),
                              ),
                            ),
                            if (_error != null) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.dangerSoft,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color:
                                        AppColors.danger.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  _error!,
                                  style:
                                      const TextStyle(color: AppColors.danger),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            ElevatedButton(
                              onPressed: _loading ? null : _submit,
                              child: _loading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Login'),
                            ),
                            if (_selectedRole == UserRole.student) ...[
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: widget.onNavigateToSignUp ??
                                    () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => SignUpView(
                                              onSignedUp: (ctx) =>
                                                  widget.onAuthenticated(
                                                      ctx, UserRole.student),
                                            ),
                                          ),
                                        ),
                                child: const Text('Create Student Account'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _roleCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required UserRole role,
  }) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _selectedRole = role),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.primarySoft,
                child: Icon(icon, color: ScholarBirdColors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.title),
                    Text(subtitle, style: AppText.subtitle),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: ScholarBirdColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResetPasswordDialog extends StatefulWidget {
  const _ResetPasswordDialog({required this.initialEmail});
  final String initialEmail;

  @override
  State<_ResetPasswordDialog> createState() => _ResetPasswordDialogState();
}

class _ResetPasswordDialogState extends State<_ResetPasswordDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialEmail);
  String? _validationError;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final email = _ctrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _validationError = 'Please enter a valid email address.');
      return;
    }
    Navigator.of(context).pop(email);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reset Password'),
      content: TextField(
        controller: _ctrl,
        keyboardType: TextInputType.emailAddress,
        decoration: InputDecoration(
          labelText: 'Email address',
          errorText: _validationError,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Send'),
        ),
      ],
    );
  }
}

/// Public signup screen restricted strictly to Student (`'user'`) accounts.
class SignUpView extends StatefulWidget {
  const SignUpView({
    super.key,
    required this.onSignedUp,
  });

  final ValueChanged<BuildContext> onSignedUp;

  @override
  State<SignUpView> createState() => _SignUpViewState();
}

class _SignUpViewState extends State<SignUpView> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String _department = 'CSE';
  String _degree = 'Undergraduate';
  bool _loading = false;
  String? _error;

  static const _departments = [
    'CSE',
    'EEE',
    'BBA',
    'Mechanical',
    'Civil',
    'Textile',
  ];
  static const _degrees = ['Undergraduate', 'Postgraduate'];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final pass = _passwordCtrl.text;
    final confirm = _confirmCtrl.text;
    if (name.isEmpty || email.isEmpty || pass.length < 6) {
      setState(
        () => _error = 'Enter your name, email, and a password (6+ chars).',
      );
      return;
    }
    if (pass != confirm) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final auth = ScholarBirdScope.of(context).authRepository;
      await auth.signUpStudent(
        name: name,
        email: email,
        password: pass,
        department: _department,
        degree: _degree,
      );
      await auth.sendEmailVerification();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Verification email sent to $email. Please check your inbox.',
          ),
        ),
      );
      widget.onSignedUp(context);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Student Account')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name'),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email Address'),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _passwordCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _confirmCtrl,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'Confirm Password'),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _department,
                  decoration: const InputDecoration(labelText: 'Department'),
                  items: _departments
                      .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _department = v);
                  },
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _degree,
                  decoration: const InputDecoration(labelText: 'Degree'),
                  items: _degrees
                      .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _degree = v);
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!,
                      style: const TextStyle(color: AppColors.danger)),
                ],
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('Create Account'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared role-routing auth gate for Mobile, Web, and Desktop entry apps.
/// Rejects suspended or banned restored sessions automatically and surfaces
/// explicit errors if profile authorization fails.
class RoleAuthGate extends StatefulWidget {
  const RoleAuthGate({
    super.key,
    required this.studentHomeBuilder,
    required this.onAuthenticated,
    required this.onSignedOut,
  });

  final WidgetBuilder studentHomeBuilder;
  final RoleAuthenticatedCallback onAuthenticated;
  final ValueChanged<BuildContext> onSignedOut;

  @override
  State<RoleAuthGate> createState() => _RoleAuthGateState();
}

class _RoleAuthGateState extends State<RoleAuthGate> {
  String? _cachedUid;
  Future<UserProfile?>? _profileFuture;

  Future<UserProfile?> _profileFutureFor(
    ScholarBirdDependencies deps,
    String uid,
  ) {
    if (_cachedUid != uid || _profileFuture == null) {
      _cachedUid = uid;
      _profileFuture = deps.userRepository.fetchProfile(uid);
    }
    return _profileFuture!;
  }

  void _retryProfile(ScholarBirdDependencies deps, String uid) {
    setState(() {
      _cachedUid = uid;
      _profileFuture = deps.userRepository.fetchProfile(uid);
    });
  }

  @override
  Widget build(BuildContext context) {
    final deps = ScholarBirdScope.of(context);
    return StreamBuilder<AuthSessionUser?>(
      stream: deps.authRepository.watchAuthState(),
      builder: (context, authSnap) {
        if (authSnap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScholarBirdLogo(size: 84),
                  SizedBox(height: 16),
                  CircularProgressIndicator(),
                ],
              ),
            ),
          );
        }
        if (authSnap.hasError) {
          return Scaffold(
            backgroundColor: ScholarBirdColors.background,
            body: ScholarBirdStateView.error(
              title: 'Authentication Error',
              message: '${authSnap.error}',
              actionLabel: 'Back to Login',
              onAction: () => widget.onSignedOut(context),
            ),
          );
        }
        final user = authSnap.data;
        if (user == null) {
          _cachedUid = null;
          _profileFuture = null;
          return LoginView(onAuthenticated: widget.onAuthenticated);
        }

        return FutureBuilder<UserProfile?>(
          future: _profileFutureFor(deps, user.uid),
          builder: (ctx, profileSnap) {
            if (profileSnap.connectionState != ConnectionState.done) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            if (profileSnap.hasError) {
              return Scaffold(
                backgroundColor: ScholarBirdColors.background,
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ScholarBirdStateView.error(
                        title: 'Unable to Verify Role',
                        message:
                            'Could not load your account authorization (${profileSnap.error}).',
                        actionLabel: 'Retry',
                        onAction: () => _retryProfile(deps, user.uid),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await deps.authRepository.signOut();
                          if (ctx.mounted) widget.onSignedOut(ctx);
                        },
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('Sign Out'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final profile = profileSnap.data;
            if (profile != null && (profile.suspended || profile.isBanned)) {
              deps.authRepository.signOut();
              return LoginView(onAuthenticated: widget.onAuthenticated);
            }
            final role = profile?.role ?? UserRole.student;
            switch (role) {
              case UserRole.admin:
                return AdminConsoleView(
                  onSignedOut: () => widget.onSignedOut(ctx),
                );
              case UserRole.moderator:
                return ModeratorWorkspaceView(
                  onSignedOut: () => widget.onSignedOut(ctx),
                );
              case UserRole.student:
                return widget.studentHomeBuilder(ctx);
            }
          },
        );
      },
    );
  }
}

/// Interactive onboarding carousel migrated from legacy `OnboardingScreen`.
class OnboardingView extends StatefulWidget {
  const OnboardingView({
    super.key,
    required this.onFinished,
  });

  final VoidCallback onFinished;

  @override
  State<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends State<OnboardingView> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const _slides = <({
    String title,
    String description,
    String assetPath,
    IconData fallbackIcon,
  })>[
    (
      title: 'Discover Scholarships',
      description:
          'Find the best scholarships tailored for your academic journey',
      assetPath: 'assets/images/onboarding1.png',
      fallbackIcon: Icons.public_rounded,
    ),
    (
      title: 'Track Applications',
      description: 'Keep track of your application progress in one place',
      assetPath: 'assets/images/onboarding2.png',
      fallbackIcon: Icons.assignment_turned_in_outlined,
    ),
    (
      title: 'Smart Filtering',
      description: 'Easily filter scholarships by field, country, and degree',
      assetPath: 'assets/images/onboarding3.png',
      fallbackIcon: Icons.tune_rounded,
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _next() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeInOut,
      );
    } else {
      widget.onFinished();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        actions: [
          TextButton(
            onPressed: widget.onFinished,
            child: const Text('Skip'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _slides.length,
                    onPageChanged: (idx) => setState(() => _currentPage = idx),
                    itemBuilder: (_, idx) {
                      final slide = _slides[idx];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Image.asset(
                              ScholarBirdAssets.path(slide.assetPath),
                              height: 220,
                              errorBuilder: (_, __, ___) => CircleAvatar(
                                radius: 64,
                                backgroundColor: ScholarBirdColors.primarySoft,
                                child: Icon(
                                  slide.fallbackIcon,
                                  size: 64,
                                  color: ScholarBirdColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 36),
                            Text(
                              slide.title,
                              textAlign: TextAlign.center,
                              style: AppText.display,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              slide.description,
                              textAlign: TextAlign.center,
                              style: AppText.subtitle,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(_slides.length, (idx) {
                          final active = idx == _currentPage;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: active ? 22 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: active
                                  ? ScholarBirdColors.primary
                                  : ScholarBirdColors.primary
                                      .withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          onPressed: _next,
                          child: Text(
                            _currentPage == _slides.length - 1
                                ? 'Get Started'
                                : 'Next',
                          ),
                        ),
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
