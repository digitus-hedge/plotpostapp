import 'package:flutter/material.dart';

import '../services/api_service.dart';
import 'login_prompt.dart';

/// Reasons for reporting a comment or a person, word for word as the server
/// expects them (models/Report.js PERSON_REPORT_REASONS).
const List<(String, String, IconData)> personReportReasons = [
  (
    'Spam or scam',
    'Fake offers, asking for advance money',
    Icons.report_gmailerrorred_rounded,
  ),
  (
    'Harassment or bullying',
    'Threats, insults or repeated unwanted messages',
    Icons.front_hand_outlined,
  ),
  (
    'Hate speech or offensive language',
    'Abuse about religion, caste, gender or similar',
    Icons.record_voice_over_outlined,
  ),
  (
    'Sexual or inappropriate content',
    'Sexual messages, photos or links',
    Icons.no_adult_content_outlined,
  ),
  (
    'Pretending to be someone else',
    'Fake agent, fake owner or a copied profile',
    Icons.person_off_outlined,
  ),
  (
    'Other reason',
    'Anything else that breaks the rules',
    Icons.more_horiz_rounded,
  ),
];

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Asks "Block <name>?", then blocks. Returns true when blocked.
Future<bool> blockPerson(
  BuildContext context, {
  required String userId,
  required String name,
}) async {
  final loggedIn = await ensureLoggedIn(
    context,
    title: 'Log in to block people',
    message: 'Blocking is saved on your PlotPost account.',
  );
  if (!loggedIn || !context.mounted) return false;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Block $name?'),
      content: const Text(
        "You won't see their posts, comments or messages, and they can't "
        "message you. They aren't told. You can unblock them in Settings → "
        'Blocked people.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Block'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;

  final result = await ApiService.setUserBlocked(userId, true);
  if (!context.mounted) return result['success'] == true;
  _snack(
    context,
    result['message']?.toString() ??
        (result['success'] == true
            ? 'Blocked.'
            : 'Could not block. Please try again.'),
  );
  return result['success'] == true;
}

/// Unblocks straight away. Returns true when unblocked.
Future<bool> unblockPerson(
  BuildContext context, {
  required String userId,
  required String name,
}) async {
  final result = await ApiService.setUserBlocked(userId, false);
  if (!context.mounted) return result['success'] == true;
  _snack(
    context,
    result['success'] == true
        ? '$name unblocked.'
        : (result['message']?.toString() ??
              'Could not unblock. Please try again.'),
  );
  return result['success'] == true;
}

/// Report sheet for a person (seller card, chat).
Future<void> reportPerson(
  BuildContext context, {
  required String userId,
  required String name,
}) {
  return _openReportSheet(
    context,
    title: 'Report $name',
    subtitle: 'Tell us what is wrong with this account. They are not told who reported them.',
    doneText: "Thanks, we'll review this account.",
    send: (reason, details) =>
        ApiService.reportUser(userId, reason: reason, details: details),
  );
}

/// Report sheet for one comment.
Future<void> reportComment(
  BuildContext context, {
  required String postId,
  required String commentId,
}) {
  return _openReportSheet(
    context,
    title: 'Report comment',
    subtitle: 'Tell us what is wrong with this comment.',
    doneText: "Thanks, we'll review this comment.",
    send: (reason, details) => ApiService.reportComment(
      postId,
      commentId,
      reason: reason,
      details: details,
    ),
  );
}

Future<void> _openReportSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required String doneText,
  required Future<Map<String, dynamic>> Function(String reason, String details)
  send,
}) async {
  final loggedIn = await ensureLoggedIn(
    context,
    title: 'Log in to report',
    message:
        'Reports come from PlotPost accounts so we can review them properly.',
  );
  if (!loggedIn || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReportSheet(title: title, subtitle: subtitle, send: send),
  );
  if (sent == true) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(doneText)));
  }
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.title,
    required this.subtitle,
    required this.send,
  });

  final String title;
  final String subtitle;
  final Future<Map<String, dynamic>> Function(String reason, String details)
  send;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final TextEditingController _details = TextEditingController();
  String? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final result = await widget.send(reason, _details.text.trim());
    if (!mounted) return;
    if (result['success'] == true) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _sending = false;
      _error =
          result['message']?.toString() ??
          'Could not send the report. Please try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.subtitle,
                style: TextStyle(
                  fontSize: 12.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              ...personReportReasons.map((reason) {
                final selected = _reason == reason.$1;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    reason.$3,
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  title: Text(
                    reason.$1,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    reason.$2,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: selected
                      ? Icon(
                          Icons.check_circle_rounded,
                          color: theme.colorScheme.primary,
                        )
                      : null,
                  onTap: _sending
                      ? null
                      : () => setState(() => _reason = reason.$1),
                );
              }),
              if (_reason != null) ...[
                const SizedBox(height: 8),
                TextField(
                  controller: _details,
                  maxLines: 2,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    hintText: 'More details (optional)',
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 6),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                ),
                onPressed: _reason == null || _sending ? null : _submit,
                icon: _sending
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.colorScheme.onError,
                        ),
                      )
                    : const Icon(Icons.flag_rounded, size: 18),
                label: Text(_sending ? 'Sending…' : 'Send report'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
