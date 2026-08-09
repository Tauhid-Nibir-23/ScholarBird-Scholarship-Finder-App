/// Sign-up screen that creates user accounts and stores profile metadata.
///
/// Public signup is restricted to Student and Moderator accounts. The
/// Admin role is never created through this flow — admin accounts are
/// managed via the existing admin Users panel.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/user_role.dart';
import 'email_verification_screen.dart';

/// Public roles a new user can sign up as.
enum SignUpRole {
  student,
  moderator,
}

/// Collects account and (for students) academic profile information for
/// new users. Accepts an optional [initialRole] so the screen can be
/// reached directly with a pre-selected role from the login flow.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({this.initialRole, super.key});

  /// Optional pre-selected role. When omitted, the screen starts with
  /// its own Student / Moderator chooser.
  final SignUpRole? initialRole;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _passwordController;
  late TextEditingController _confirmPasswordController;

  SignUpRole? _selectedRole;
  String? _selectedDepartment;
  String? _selectedDegree;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  final List<String> departments = [
    'CSE',
    'EEE',
    'BBA',
    'Mechanical',
    'Civil',
    'Textile',
  ];
  final List<String> degrees = ['Undergraduate', 'Postgraduate'];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _confirmPasswordController = TextEditingController();
    _selectedRole = widget.initialRole;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final role = _selectedRole;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F7FB),
        elevation: 0,
        leading: GestureDetector(
          onTap: () => Navigator.of(context).pop(),
          child: const Padding(
            padding: EdgeInsets.all(8),
            child: Icon(Icons.arrow_back_rounded,
                color: Color(0xFF1A1A2E), size: 28),
          ),
        ),
        title: const Text(
          'Create Account',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1A1A2E),
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                if (role == null)
                  _buildRoleChooser()
                else ...[
                  Text(
                    'Join ScholarBird Today',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1A1A2E),
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    role == SignUpRole.student
                        ? 'Start your journey towards your dream scholarship'
                        : 'Create your moderator account',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: Color(0xFF6B7A95),
                    ),
                  ),
                  SizedBox(height: size.height * 0.04),
                  _buildForm(role),
                ],
                SizedBox(height: size.height * 0.04),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoleChooser() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Who are you?',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1A1A2E),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Pick the type of account you want to create. Admin accounts are not created here.',
          style: TextStyle(
            fontSize: 13,
            color: Color(0xFF6B7A95),
          ),
        ),
        const SizedBox(height: 24),
        _RoleChoice(
          icon: Icons.school_outlined,
          title: 'Student',
          subtitle: 'Discover scholarships and track applications',
          onTap: () => setState(() => _selectedRole = SignUpRole.student),
        ),
        const SizedBox(height: 12),
        _RoleChoice(
          icon: Icons.shield_outlined,
          title: 'Moderator',
          subtitle: 'Help moderate the ScholarBird community',
          onTap: () => setState(() => _selectedRole = SignUpRole.moderator),
        ),
      ],
    );
  }

  Widget _buildForm(SignUpRole role) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CustomTextField(
          controller: _nameController,
          hintText: 'Full Name',
          prefixIcon: Icons.person_outline,
        ),
        const SizedBox(height: 16),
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
        const SizedBox(height: 16),
        CustomTextField(
          controller: _confirmPasswordController,
          hintText: 'Confirm Password',
          prefixIcon: Icons.lock_outline,
          obscureText: _obscureConfirmPassword,
          suffixIcon: GestureDetector(
            onTap: () => setState(() =>
                _obscureConfirmPassword = !_obscureConfirmPassword),
            child: Icon(
              _obscureConfirmPassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: const Color(0xFF5B7AE8),
            ),
          ),
        ),
        if (role == SignUpRole.student) ...[
          const SizedBox(height: 20),
          CustomDropdownField(
            label: 'Department',
            hint: 'Select your department',
            value: _selectedDepartment,
            items: departments,
            prefixIcon: Icons.school_outlined,
            onChanged: (value) =>
                setState(() => _selectedDepartment = value),
          ),
          const SizedBox(height: 16),
          CustomDropdownField(
            label: 'Degree',
            hint: 'Select your degree',
            value: _selectedDegree,
            items: degrees,
            prefixIcon: Icons.book_outlined,
            onChanged: (value) => setState(() => _selectedDegree = value),
          ),
        ],
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: _isLoading ? null : () => _handleSignUp(role),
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
                  'Create Account',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    letterSpacing: 0.5,
                  ),
                ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'Already have an account? ',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: Color(0xFF6B7A95),
              ),
            ),
            GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: const Text(
                'Login',
                style: TextStyle(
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
    );
  }

  Future<void> _handleSignUp(SignUpRole role) async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      _showErrorDialog('Please fill all required fields');
      return;
    }

    if (password != confirmPassword) {
      _showErrorDialog('Passwords do not match');
      return;
    }

    if (password.length < 6) {
      _showErrorDialog('Password must be at least 6 characters');
      return;
    }

    if (role == SignUpRole.student &&
        (_selectedDepartment == null || _selectedDegree == null)) {
      _showErrorDialog('Please select department and degree');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final userCredential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Build the user document. Existing student fields are preserved
      // exactly; the new `role` field is the only added value.
      final userRole = role == SignUpRole.student
          ? UserRole.student
          : UserRole.moderator;

      final Map<String, dynamic> userDoc = <String, dynamic>{
        'name': name,
        'email': email,
        'role': userRole.value,
        'createdAt': Timestamp.now(),
      };

      if (role == SignUpRole.student) {
        userDoc.addAll(<String, dynamic>{
          'department': _selectedDepartment,
          'degree': _selectedDegree,
          'education': _selectedDegree,
          'cgpa': 0,
          'country': '',
          'skills': <String>[],
          'subscriptionStatus': 'free',
          'subscriptionExpiry': null,
          'freeApplicationsLeft': 3,
        });
      }

      await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .set(userDoc);

      await FirebaseAuth.instance.currentUser?.updateDisplayName(name);

      // Send the verification email and forward the outcome to the verify
      // screen so the user immediately knows whether the email was sent
      // (or whether they need to use the Resend button).
      String? verifyMessage;
      try {
        await FirebaseAuth.instance.currentUser?.sendEmailVerification();
        verifyMessage =
            'OK:A verification email has been sent to $email. '
                'Check your inbox (and spam folder) and tap "I Have '
                'Verified" once you confirm it.';
      } catch (e) {
        verifyMessage =
            'We couldn\'t send the verification email automatically. '
            'Please tap "Resend Email" below. (${_shortError(e)})';
      }

      if (mounted) {
        Navigator.of(context).pushReplacementNamed(
          '/verify-email',
          arguments: EmailVerificationScreenArgs(
            email: email,
            reason: EmailVerificationReason.justSignedUp,
            initialMessage: verifyMessage,
          ),
        );
      }
    } catch (e) {
      var errorMessage = 'Sign up failed: Please try again';
      final errorStr = e.toString().toLowerCase();

      if (errorStr.contains('email-already-in-use') ||
          errorStr.contains('already in use')) {
        errorMessage = 'Email is already in use';
      } else if (errorStr.contains('invalid-email') ||
          errorStr.contains('invalid email')) {
        errorMessage = 'Email address is not valid';
      } else if (errorStr.contains('weak-password') ||
          errorStr.contains('too weak')) {
        errorMessage = 'Password is too weak';
      } else if (errorStr.contains('configuration-not-found')) {
        errorMessage =
            'Firebase Auth is not enabled. In Firebase Console: Authentication > Get started > Sign-in method > Email/Password = Enable. Also add localhost to Authorized domains.';
      } else if (errorStr.contains('unauthorized')) {
        errorMessage = 'Authentication failed';
      } else if (e.toString().isNotEmpty) {
        final firstLine = e.toString().split('\n').first;
        if (firstLine.length < 100) {
          errorMessage = 'Sign up failed: $firstLine';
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

  /// Returns a short, user-friendly summary of an exception thrown while
  /// sending the initial verification email. Mirrors the friendly mapping
  /// used by the signup catch block so the banner shown on the verify
  /// screen stays consistent with the rest of the error UX.
  String _shortError(Object error) {
    final raw = error.toString().toLowerCase();
    if (raw.contains('too-many-requests') || raw.contains('too many')) {
      return 'Too many attempts — try again in a minute.';
    }
    if (raw.contains('network') || raw.contains('socket')) {
      return 'Network error — check your connection.';
    }
    if (raw.contains('requires-recent-login')) {
      return 'Session expired — please log in again.';
    }
    if (raw.contains('configuration-not-found')) {
      return 'Email service not configured.';
    }
    final firstLine = error.toString().split('\n').first.trim();
    if (firstLine.length > 80) {
      return '${firstLine.substring(0, 77)}...';
    }
    return firstLine.isEmpty ? 'Unknown error.' : firstLine;
  }
}

class _RoleChoice extends StatelessWidget {
  const _RoleChoice({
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

// Reusable Custom TextField Widget (preserves the existing visual).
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

// Reusable Custom Dropdown Field Widget (preserves the existing visual).
class CustomDropdownField extends StatelessWidget {
  const CustomDropdownField({
    required this.items,
    required this.label,
    required this.onChanged,
    required this.prefixIcon,
    this.hint = '',
    this.value,
    super.key,
  });
  final String label;
  final String hint;
  final String? value;
  final List<String> items;
  final IconData prefixIcon;
  final Function(String?) onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1A1A2E),
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: const Color(0xFFE5E7EB), width: 1.5),
            ),
            child: DropdownButtonFormField<String>(
              initialValue: value,
              decoration: InputDecoration(
                hintText: hint,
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
                filled: true,
                fillColor: Colors.white,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              items: items
                  .map((item) => DropdownMenuItem<String>(
                        value: item,
                        child: Text(
                          item,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF1A1A2E),
                          ),
                        ),
                      ))
                  .toList(),
              onChanged: onChanged,
              isExpanded: true,
              icon: const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Icon(
                  Icons.expand_more,
                  color: Color(0xFF5B7AE8),
                  size: 24,
                ),
              ),
              dropdownColor: Colors.white,
            ),
          ),
        ],
      );
}
