import 'package:flutter/material.dart';

import '../screens/verify_code_screen.dart';
import '../services/api_service.dart';

/// Posting a listing, sending interest, chatting and commenting need a
/// confirmed email. Call this after [ensureLoggedIn]: it returns true right
/// away for confirmed accounts, and otherwise offers to send a 6-digit code
/// and opens the code screen. True once the email is confirmed.
///
/// Older saved logins don't know yet: they go ahead, and the server answers
/// with emailNotVerified if needed (see [handleEmailNotVerified]).
Future<bool> ensureEmailVerified(BuildContext context) async {
  final user = await ApiService.getUser();
  if (user == null || user['isEmailVerified'] != false) return true;
  if (!context.mounted) return false;
  return askToVerifyEmail(context, email: user['email']?.toString() ?? '');
}

/// For a server answer: when it says the email isn't confirmed yet, asks to
/// verify. True when it's now confirmed (try the action again).
Future<bool> handleEmailNotVerified(
  BuildContext context,
  Map<String, dynamic> result,
) async {
  if (result['emailNotVerified'] != true) return false;
  final user = await ApiService.getUser();
  if (user != null && user['isEmailVerified'] != false) {
    // The saved copy was out of date.
    await _saveVerified(user, false);
  }
  if (!context.mounted) return false;
  return askToVerifyEmail(
    context,
    email: result['email']?.toString() ?? user?['email']?.toString() ?? '',
  );
}

Future<void> _saveVerified(Map<String, dynamic> user, bool verified) =>
    ApiService.saveCachedUser({...user, 'isEmailVerified': verified});

/// "Confirm your email" sheet → sends a code → the code screen.
Future<bool> askToVerifyEmail(
  BuildContext context, {
  required String email,
}) async {
  final send = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.mark_email_read_outlined,
                size: 40,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                'Confirm your email first',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                email.isEmpty
                    ? 'We\'ll email you a 6-digit code. It keeps PlotPost free of fake accounts.'
                    : 'We\'ll send a 6-digit code to $email. It keeps PlotPost free of fake accounts.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.pop(sheetContext, true),
                child: const Text('Send code'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(sheetContext, false),
                child: const Text('Not now'),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (send != true || !context.mounted) return false;

  final result = await ApiService.resendVerification();
  if (!context.mounted) return false;
  final message = result['message']?.toString() ?? '';
  // Already confirmed (another phone): just save that.
  if (message.contains('already verified')) {
    final user = await ApiService.getUser();
    if (user != null) await _saveVerified(user, true);
    return true;
  }
  // A code sent less than a minute ago (429) still works; anything else is an error.
  final codeOnTheWay =
      result['success'] == true || message.contains('wait a minute');
  if (!codeOnTheWay) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message.isEmpty ? 'Could not send the code.' : message),
        ),
      );
    return false;
  }
  if (!context.mounted) return false;
  await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => VerifyCodeScreen(
        purpose: CodePurpose.verifyEmail,
        email: email,
        continueToApp: false,
      ),
    ),
  );
  // The code screen saves the account when the code is right.
  final user = await ApiService.getUser();
  return user?['isEmailVerified'] == true;
}
