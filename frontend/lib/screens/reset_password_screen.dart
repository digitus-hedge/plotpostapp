import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../widgets/auth_field.dart';
import 'browse_screen.dart';

/// Same rule the server uses for new passwords: 8-72 characters with at
/// least one letter and one number.
String? validateNewPassword(String? val) {
  if (val == null || val.isEmpty) return 'Please enter a password';
  if (val.length < 8) return 'Password must be at least 8 characters';
  if (val.length > 72) return 'Password must be at most 72 characters';
  if (!RegExp(r'[A-Za-z]').hasMatch(val)) {
    return 'Password must include at least one letter';
  }
  if (!RegExp(r'[0-9]').hasMatch(val)) {
    return 'Password must include at least one number';
  }
  return null;
}

/// Forgot Password, step 2: type the 6-digit code from the email and a new
/// password. On success the user is logged in and goes to the app.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, required this.email});

  final String email;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isLoading = false;
  bool _isResending = false;

  @override
  void dispose() {
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _showMessage(String message, {bool success = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    final result = await ApiService.resetPassword(
      email: widget.email,
      code: _codeController.text,
      newPassword: _passwordController.text,
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    final success = result['success'] == true;
    _showMessage(
      result['message']?.toString() ??
          (success
              ? 'Your password has been reset.'
              : 'That code did not work.'),
      success: success,
    );
    if (success) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const BrowseScreen()),
        (_) => false,
      );
    }
  }

  Future<void> _resend() async {
    setState(() => _isResending = true);
    final result = await ApiService.forgotPassword(widget.email);
    if (!mounted) return;
    setState(() => _isResending = false);
    _showMessage(
      result['message']?.toString() ?? 'Code sent.',
      success: result['success'] == true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 92,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Image.asset(
            theme.brightness == Brightness.dark
                ? 'assets/plotpost_logo_light.png'
                : 'assets/plotpost_logo_dark.png',
            height: 32,
            fit: BoxFit.contain,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 28),
              Text(
                'Set a new password',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Enter the 6-digit code we sent to ${widget.email}.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 32),
              AuthField(
                controller: _codeController,
                hint: '6-digit code',
                icon: Icons.pin_outlined,
                keyboardType: TextInputType.number,
                validator: (val) {
                  if (val == null || !RegExp(r'^\d{6}$').hasMatch(val.trim())) {
                    return 'Please enter the 6-digit code';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              AuthField(
                controller: _passwordController,
                hint: 'New password',
                icon: Icons.lock_outline_rounded,
                obscure: true,
                validator: validateNewPassword,
              ),
              const SizedBox(height: 12),
              AuthField(
                controller: _confirmController,
                hint: 'Confirm new password',
                icon: Icons.lock_outline_rounded,
                obscure: true,
                validator: (val) => val != _passwordController.text
                    ? 'Passwords do not match'
                    : null,
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                height: 49,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                  ),
                  onPressed: _isLoading ? null : _submit,
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Reset password'),
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _isResending ? null : _resend,
                child: Text(_isResending ? 'Sending…' : 'Send a new code'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
