import 'package:flutter/material.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import '../widgets/safety_actions.dart';

/// Settings → Blocked people: everyone you blocked, with Unblock.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  List<Map<String, dynamic>> _users = [];
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _users.isEmpty;
      _error = null;
    });
    final result = await ApiService.getBlockedUsers();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result['success'] == true && result['users'] is List) {
        _users = (result['users'] as List)
            .whereType<Map<String, dynamic>>()
            .toList();
      } else {
        _error =
            result['message']?.toString() ?? 'Could not load blocked people.';
      }
    });
  }

  Future<void> _unblock(Map<String, dynamic> user) async {
    final id = PropertyPost.idOf(user);
    if (id == null || _busy.contains(id)) return;
    final name = user['name']?.toString() ?? 'This person';
    setState(() => _busy.add(id));
    final done = await unblockPerson(context, userId: id, name: name);
    if (!mounted) return;
    setState(() {
      _busy.remove(id);
      if (done) _users.removeWhere((u) => PropertyPost.idOf(u) == id);
    });
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    return parts.map((p) => p[0]).take(2).join().toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null || _users.isEmpty) {
      final failed = _error != null;
      body = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 80, 24, 24),
        children: [
          Icon(
            failed ? Icons.cloud_off_rounded : Icons.block_rounded,
            size: 46,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            failed ? 'Could not load blocked people' : 'No one is blocked',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            failed ? _error! : 'People you block from a chat, a comment or a seller card show up here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (failed) ...[
            const SizedBox(height: 14),
            Center(
              child: FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ),
          ],
        ],
      );
    } else {
      body = ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _users.length,
        separatorBuilder: (context, index) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final user = _users[index];
          final id = PropertyPost.idOf(user) ?? '';
          final name = user['name']?.toString() ?? 'PlotPost user';
          final photo = user['profileImage']?.toString() ?? '';
          return ListTile(
            leading: CircleAvatar(
              backgroundImage: photo.startsWith('http')
                  ? NetworkImage(photo)
                  : null,
              child: photo.startsWith('http') ? null : Text(_initials(name)),
            ),
            title: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            trailing: OutlinedButton(
              onPressed: _busy.contains(id) ? null : () => _unblock(user),
              child: const Text('Unblock'),
            ),
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Blocked people',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}
