import 'package:flutter/material.dart';

import '../screens/auth_form_screen.dart';
import '../services/api_service.dart';
import '../services/saved_posts_store.dart';
import 'terms_gate.dart';

/// Makes sure the user is logged in before an action that needs an account
/// (Show Interest, Report, comments). Guests see a short prompt that opens
/// the normal login or sign-up screen and comes back here afterwards.
///
/// Returns true when logged in (right away if they already were).
Future<bool> ensureLoggedIn(
  BuildContext context, {
  String title = 'Log in to contact the seller',
  String message =
      'Sellers reply to people with a PlotPost account. It only takes a minute.',
}) async {
  if (await ApiService.isLoggedIn()) return true;
  if (!context.mounted) return false;

  final choice = await showModalBottomSheet<String>(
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
                Icons.lock_person_rounded,
                size: 40,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.pop(sheetContext, 'login'),
                child: const Text('Log in'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(sheetContext, 'signup'),
                child: const Text('Create an account'),
              ),
            ],
          ),
        ),
      );
    },
  );
  if (choice == null || !context.mounted) return false;

  final loggedIn = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => AuthFormScreen(
        isSignUp: choice == 'signup',
        returnOnSuccess: true,
      ),
    ),
  );
  if (loggedIn != true || !await ApiService.isLoggedIn()) return false;

  // Older accounts agree to the Terms of Use before posting anything.
  if (!context.mounted || !await ensureTermsAccepted(context)) return false;

  // Saves made as a guest move to the account now.
  await SavedPostsStore.instance.load();
  // Lists loaded as a guest (hidden phone numbers) reload.
  ApiService.loggedInChanged.value++;
  return true;
}
