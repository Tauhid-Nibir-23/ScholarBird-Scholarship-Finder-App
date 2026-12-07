/// Login entry point with role-based selection.
///
/// The screen preserves the existing ScholarBird theme and the existing
/// Firebase email/password + password-reset flow. The first step is a
/// role chooser (Student / Moderator / Admin). After Firebase
/// authentication, the actual stored role on `users/{uid}` is re-read
/// and verified — the chooser is only an entry hint, never proof of
/// authorization.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/role_navigation.dart';
import '../../services/user_role.dart';
import 'email_verification_screen.dart';
import 'signup_screen.dart';

/// Authenticated role the user is attempting to sign in as.
enum _LoginRole {
  student,
  moderator,
  admin,
}

/// Maps this screen's private chooser enum onto [SignUpRole.student].
/// Moderator and Admin accounts cannot be created via public signup.
SignUpRole _roleToSignUpRole(_LoginRole role) => SignUpRole.student;

/// Entry screen that lets the user pick which role to sign in with and
/// then completes email/password authentication. The chosen role is
/// verified against the Firestore user document before any privileged
/// route is granted.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  /// Step 1 = role chooser, Step 2 = role-specific login form.
  int _step = 1;
  _LoginRole? _selectedRole;

  void _selectRole(_LoginRole role) {
    setState(() {
      _selectedRole = role;
      _step = 2;
    });
  }

  void _backToRoleChooser() {
    setState(() {
      _selectedRole = null;
      _step = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    return _LoginScreenScaffold(
      onBack: _step == 2 ? _backToRoleChooser : null,
      child: _step == 1 || _selectedRole == null
          ? _RoleChooser(onSelect: _selectRole)
          : _RoleLoginForm(
              role: _selectedRole!,
              onBack: _backToRoleChooser,
            ),
    );
  }
}

/// Shared scaffold used by both steps so the visual identity stays
/// identical to the rest of ScholarBird.
class _LoginScreenScaffold extends StatelessWidget {
  const _LoginScreenScaffold({required this.child, this.onBack});

  final Widget child;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: onBack == null
          ? null
          : AppBar(
              backgroundColor: const Color(0xFFF5F7FB),
              elevation: 0,
              leading: GestureDetector(
                onTap: onBack,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(
                    Icons.arrow_back_rounded,
                    color: Color(0xFF1A1A2E),
                    size: 28,
                  ),
                ),
              ),
              centerTitle: true,
              title: const Text(
                'Sign In',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1A1A2E),
                ),
              ),
            ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: size.height * 0.05),
                const _LoginHeader(),
                SizedBox(height: size.height * 0.06),
                child,
                SizedBox(height: size.height * 0.04),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Logo + brand block reused on both steps.
class _LoginHeader extends StatelessWidget {
  const _LoginHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF5B7AE8), Color(0xFF3D5AC1)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0052CC).withValues(alpha: 0.2),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Image.asset(
            'assets/images/Logo_ScholarBird.png',
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => const Icon(
              Icons.school_outlined,
              size: 50,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'ScholarBird',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1A1A2E),
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Discover Your Path to Success',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: Color(0xFF6B7A95),
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }
}

/// Step 1 — the role chooser shown to all new visitors.
class _RoleChooser extends StatelessWidget {
  const _RoleChooser({required this.onSelect});

  final ValueChanged<_LoginRole> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Welcome Back',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1A1A2E),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Choose how you want to continue',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: Color(0xFF6B7A95),
          ),
        ),
        const SizedBox(height: 24),
        _RoleTile(
          icon: Icons.school_outlined,
          title: 'Student',
          subtitle: 'Discover scholarships and track applications',
          onTap: () => onSelect(_LoginRole.student),
        ),
        const SizedBox(height: 12),
        _RoleTile(
          icon: Icons.shield_outlined,
          title: 'Moderator',
          subtitle: 'Help moderate the ScholarBird community',
          onTap: () => onSelect(_LoginRole.moderator),
        ),
        const SizedBox(height: 12),
        _RoleTile(
          icon: Icons.admin_panel_settings_outlined,
          title: 'Admin',
          subtitle: 'Administrator access',
          onTap: () => onSelect(_LoginRole.admin),
        ),
      ],
    );
  }
}

/// Large tappable card used for each role in the chooser.
class _RoleTile extends StatelessWidget {
  const _RoleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE5E7EB), width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFF5B7AE8).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: const Color(0xFF5B7AE8), size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF6B7A95),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: Color(0xFF5B7AE8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Step 2 — the existing email/password form, prefaced by the selected
/// role. After Firebase Auth verifies credentials the actual stored
/// role is read from Firestore and matched against the chosen role.
class _RoleLoginForm extends StatefulWidget {
  const _RoleLoginForm({required this.role, required this.onBack});

  final _LoginRole role;
  final VoidCallback onBack;

  @override
  State<_RoleLoginForm> createState() => _RoleLoginFormState();
}

class _RoleLoginFormState extends State<_RoleLoginForm> {
  late TextEditingController _emailController;
  late TextEditingController _passwordController;
  bool _obscurePassword = true;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String get _roleTitle {
    switch (widget.role) {
      case _LoginRole.student:
        return 'Student';
      case _LoginRole.moderator:
        return 'Moderator';
      case _LoginRole.admin:
        return 'Admin';
    }
  }

  String get _roleMismatchMessage {
    switch (widget.role) {
      case _LoginRole.student:
        return 'This account is not registered as a Student.';
      case _LoginRole.moderator:
        return 'This account is not registered as a Moderator.';
      case _LoginRole.admin:
        return 'This account is not registered as an Admin.';
    }
  }

  String get _signupHint {
    switch (widget.role) {
      case _LoginRole.student:
        return 'Create Student Account';
      case _LoginRole.moderator:
      case _LoginRole.admin:
        // Moderator and Admin accounts are granted server-side, not via public signup.
        return '';
    }
  }

  Future<void> _handleForgotPassword() async {
    final emailController = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Reset Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
                'Enter your email address to receive a password reset link.'),
            const SizedBox(height: 16),
            TextField(
              controller: emailController,
              decoration: InputDecoration(
                hintText: 'Email Address',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                prefixIcon: const Icon(Icons.mail_outline),
              ),
              keyboardType: TextInputType.emailAddress,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              emailController.dispose();
              Navigator.of(context).pop();
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF5B7AE8),
            ),
            onPressed: () async {
              final email = emailController.text.trim();
              if (email.isEmpty) {
                Navigator.of(context).pop();
                emailController.dispose();
                _showErrorDialog('Please enter your email address');
                return;
              }
              try {
                await FirebaseAuth.instance
                    .sendPasswordResetEmail(email: email);
                if (mounted) {
                  Navigator.of(context).pop();
                  emailController.dispose();
                  _showSuccessDialog(
                      'Password reset email sent to $email. Check your inbox.');
                }
              } catch (e) {
                Navigator.of(context).pop();
                emailController.dispose();
                var errorMessage = 'Failed to send reset email';
                final errorStr = e.toString().toLowerCase();
                if (errorStr.contains('user-not-found')) {
                  errorMessage = 'No account found with this email address';
                } else if (errorStr.contains('invalid-email')) {
                  errorMessage = 'Invalid email address';
                } else if (errorStr.contains('too-many-requests')) {
                  errorMessage =
                      'Too many reset requests. Please try again later';
                }
                if (mounted) _showErrorDialog(errorMessage);
              }
            },
            child: const Text('Send Reset Link'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _showErrorDialog('Please enter email and password');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final credential = await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: email, password: password);

      try {
        await credential.user?.reload();
      } catch (_) {
        // Reload is best-effort — fall back to the credential as-is.
      }

      final currentUser = FirebaseAuth.instance.currentUser;
      final isVerified = currentUser?.emailVerified ?? false;
      if (!isVerified) {
        await FirebaseAuth.instance.signOut();
        if (mounted) {
          Navigator.of(context).pushReplacementNamed(
            '/verify-email',
            arguments: EmailVerificationScreenArgs(
              email: email,
              reason: EmailVerificationReason.unverifiedLogin,
            ),
          );
        }
        return;
      }

      // Re-read the actual stored role. The chooser is only a hint.
      final stored = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser!.uid)
          .get();
      final actualRole = UserRoleValues.fromValue(stored.data()?['role']);

      final expected = switch (widget.role) {
        _LoginRole.student => UserRole.student,
        _LoginRole.moderator => UserRole.moderator,
        _LoginRole.admin => UserRole.admin,
      };

      if (actualRole != expected) {
        await FirebaseAuth.instance.signOut();
        if (mounted) _showErrorDialog(_roleMismatchMessage);
        return;
      }

      final route = await RoleNavigation.routeForUser(currentUser.uid);
      if (mounted) {
        Navigator.of(context).pushReplacementNamed(route);
      }
    } catch (e) {
      var errorMessage = 'Login failed: Please try again';
      final errorStr = e.toString().toLowerCase();

      if (errorStr.contains('user-not-found') ||
          errorStr.contains('not found')) {
        errorMessage = 'User not found. Please check your email';
      } else if (errorStr.contains('wrong-password') ||
          errorStr.contains('wrong password')) {
        errorMessage = 'Incorrect password';
      } else if (errorStr.contains('invalid-credential') ||
          errorStr.contains('invalid email')) {
        errorMessage = 'Invalid email or password';
      } else if (errorStr.contains('user-disabled')) {
        errorMessage = 'This account has been disabled';
      } else if (errorStr.contains('configuration-not-found')) {
        errorMessage =
            'Firebase Auth is not enabled. In Firebase Console: Authentication > Get started > Sign-in method > Email/Password = Enable. Also add localhost to Authorized domains.';
      } else if (errorStr.contains('unauthorized')) {
        errorMessage = 'Authentication failed';
      } else if (e.toString().isNotEmpty) {
        final firstLine = e.toString().split('\n').first;
        if (firstLine.length < 100) {
          errorMessage = 'Login failed: $firstLine';
        }
      }
      if (mounted) _showErrorDialog(errorMessage);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showSuccessDialog(String message) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Success'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Sign in as $_roleTitle',
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1A1A2E),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Enter your email and password to continue',
          style: TextStyle(
            fontSize: 14,
            color: Color(0xFF6B7A95),
          ),
        ),
        const SizedBox(height: 24),
        CustomTextField(
          controller: _emailController,
          hintText: 'Email Address',
          prefixIcon: Icons.mail_outline,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 16),
        CustomTextField(
          controller: _passwordController,
          hintText: 'Password',
          prefixIcon: Icons.lock_outline,
          obscureText: _obscurePassword,
          suffixIcon: GestureDetector(
            onTap: () =>
                setState(() => _obscurePassword = !_obscurePassword),
            child: Icon(
              _obscurePassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: const Color(0xFF5B7AE8),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _handleForgotPassword,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
              minimumSize: const Size.square(20),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Forgot Password?',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF5B7AE8),
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleLogin,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF5B7AE8),
            disabledBackgroundColor:
                const Color(0xFF5B7AE8).withValues(alpha: 0.5),
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 3,
          ),
          child: _isLoading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor:
                        AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Text(
                  'Login',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
        ),
        if (_signupHint.isNotEmpty) ...[
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                "Don't have an account? ",
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF6B7A95),
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SignUpScreen(
                      initialRole: _roleToSignUpRole(widget.role),
                    ),
                  ),
                ),
                child: Text(
                  _signupHint,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF5B7AE8),
                    decoration: TextDecoration.underline,
                    decorationColor: Color(0xFF5B7AE8),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Reusable TextField that keeps the existing ScholarBird login visual
/// language exactly as it was.
class CustomTextField extends StatelessWidget {
  const CustomTextField({
    required this.controller,
    required this.hintText,
    required this.prefixIcon,
    this.keyboardType,
    this.maxLines = 1,
    this.obscureText = false,
    this.suffixIcon,
    this.validator,
    super.key,
  });
  final TextEditingController controller;
  final String hintText;
  final IconData prefixIcon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final Widget? suffixIcon;
  final String? Function(String?)? validator;
  final int maxLines;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        maxLines: obscureText ? 1 : maxLines,
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: Color(0xFFB4BAC4),
          ),
          prefixIcon: Icon(
            prefixIcon,
            color: const Color(0xFF5B7AE8),
            size: 22,
          ),
          suffixIcon: suffixIcon != null
              ? Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: suffixIcon,
                )
              : null,
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: Color(0xFFE5E7EB), width: 1.5),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: Color(0xFFE5E7EB), width: 1.5),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: Color(0xFF5B7AE8), width: 2),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: Color(0xFFEF4444), width: 1.5),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:
                const BorderSide(color: Color(0xFFEF4444), width: 2),
          ),
        ),
      );
}
