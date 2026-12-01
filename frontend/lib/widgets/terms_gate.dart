import 'package:flutter/material.dart';

import '../screens/terms_privacy_screen.dart';
import '../screens/welcome_screen.dart';
import '../services/api_service.dart';

bool _gateOpen = false;

bool _hasAccepted(Object? user) =>
    user is Map && (user['termsAcceptedAt']?.toString() ?? '').isNotEmpty;

/// Logged-in accounts that haven't agreed to the Terms of Use yet (Google
/// sign-ups, and accounts made before the sign-up checkbox) must agree before
/// they can use the app. The screen can't be skipped: Agree, or Log out.
///
/// Returns true when the terms are accepted (or the user is a guest), false
/// when they chose Log out.
Future<bool> ensureTermsAccepted(BuildContext context) async {
  if (_gateOpen || !await ApiService.isLoggedIn()) return true;
  if (_hasAccepted(await ApiService.getUser())) return true;

  // The copy saved on the phone may be older than the server's.
  final profile = await ApiService.getProfile();
  if (_hasAccepted(profile['user'])) return true;
  // Offline: ask again next time rather than locking the user out.
  if (profile['success'] != true || profile['offline'] == true) return true;
  if (!context.mounted) return false;

  _gateOpen = true;
  try {
    final agreed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(canPop: false, child: _TermsDialog()),
    );
    if (agreed == true) return true;

    await ApiService.logout();
    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
        (_) => false,
      );
    }
    return false;
  } finally {
    _gateOpen = false;
  }
}

class _TermsDialog extends StatefulWidget {
  const _TermsDialog();

  @override
  State<_TermsDialog> createState() => _TermsDialogState();
}

class _TermsDialogState extends State<_TermsDialog> {
  bool _saving = false;
  String? _error;

  Future<void> _agree() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ApiService.acceptTerms();
    if (!mounted) return;
    if (result['success'] == true) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _saving = false;
      _error =
          result['message']?.toString() ?? 'Could not save. Please try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Terms of Use'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Before you continue, please agree to the PlotPost Terms of Use. '
            'PlotPost has zero tolerance for abusive, hateful, sexual or scam '
            'content and for abusive users. Reported content is reviewed within '
            '24 hours and accounts that break the rules are removed.',
          ),
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const TermsPrivacyScreen(initialIndex: 1),
              ),
            ),
            child: const Text('Read the Terms of Use'),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: colors.error, fontSize: 12.5),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Log out'),
        ),
        FilledButton(
          onPressed: _saving ? null : _agree,
          child: Text(_saving ? 'Saving…' : 'Agree and continue'),
        ),
      ],
    );
  }
}
