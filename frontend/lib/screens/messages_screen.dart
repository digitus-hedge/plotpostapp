import 'dart:async';

import 'package:flutter/material.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import 'chat_screen.dart';

class Conversation {
  const Conversation({
    required this.id,
    required this.userName,
    required this.userAvatarInitials,
    required this.lastMessage,
    required this.timeAgo,
    this.isOnline = false,
    this.isUnread = false,
    this.unreadCount = 0,
    this.otherUserId,
    this.post,
  });

  final String id;
  final String userName;
  final String userAvatarInitials;
  final String lastMessage;
  final String timeAgo;
  final bool isOnline;
  final bool isUnread;
  final int unreadCount;
  final String? otherUserId;
  final PropertyPost? post;

  /// One chat from GET /api/chats. Missing fields never crash.
  factory Conversation.fromJson(Map<String, dynamic> json) {
    final other = json['other'] is Map<String, dynamic>
        ? json['other'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final name = other['name']?.toString().trim() ?? '';
    final userName = name.isEmpty ? 'PlotPost user' : name;
    final last = json['lastMessage'] is Map<String, dynamic>
        ? json['lastMessage'] as Map<String, dynamic>
        : null;
    final lastText = last?['text']?.toString() ?? '';
    final unread = json['unread'] is num ? (json['unread'] as num).toInt() : 0;
    final postJson = json['post'] is Map<String, dynamic>
        ? json['post'] as Map<String, dynamic>
        : null;
    return Conversation(
      id: PropertyPost.idOf(json) ?? '',
      userName: userName,
      userAvatarInitials: _initials(userName),
      lastMessage: last?['fromMe'] == true ? 'You: $lastText' : lastText,
      timeAgo: PropertyPost.timeAgo(
        last?['sentAt']?.toString() ?? json['lastMessageAt']?.toString(),
      ),
      isUnread: unread > 0,
      unreadCount: unread,
      otherUserId: PropertyPost.idOf(other),
      post: postJson == null ? null : PropertyPost.fromJson(postJson),
    );
  }

  static String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
}

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  final List<Conversation> _conversations = [];
  bool _isLoading = true;
  String? _error;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    // New messages show up while this list is open.
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _load(quiet: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// GET /api/chats. [quiet] = background refresh: no spinner, no error.
  Future<void> _load({bool quiet = false}) async {
    if (!await ApiService.isLoggedIn()) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Log in to see your messages.';
      });
      return;
    }
    if (!quiet && mounted) {
      setState(() {
        if (_conversations.isEmpty) _isLoading = true;
        _error = null;
      });
    }
    final res = await ApiService.getChats();
    if (!mounted) return;
    if (res['success'] == true && res['chats'] is List) {
      final chats = (res['chats'] as List)
          .whereType<Map<String, dynamic>>()
          .map(Conversation.fromJson)
          .where((chat) => chat.id.isNotEmpty)
          .toList();
      setState(() {
        _conversations
          ..clear()
          ..addAll(chats);
        _isLoading = false;
        _error = null;
      });
      return;
    }
    if (quiet) return;
    final message =
        res['message']?.toString() ?? 'Could not load your messages.';
    setState(() {
      _isLoading = false;
      if (_conversations.isEmpty) _error = message;
    });
    if (_conversations.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _openChat(Conversation conversation) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          chatId: conversation.id,
          recipientUserId: conversation.otherUserId,
          userName: conversation.userName,
          userInitials: conversation.userAvatarInitials,
          post: conversation.post,
        ),
      ),
    );
    // Back from the chat: unread counts and last messages have changed.
    if (mounted) _load(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final filtered = _conversations.where((conv) {
      final query = _searchQuery.trim().toLowerCase();
      if (query.isEmpty) return true;
      return conv.userName.toLowerCase().contains(query) ||
          conv.lastMessage.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: theme.colorScheme.onSurface,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Direct Messages',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'New message',
            icon: Icon(
              Icons.edit_note_rounded,
              size: 26,
              color: theme.colorScheme.onSurface,
            ),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => NewMessageScreen(recipients: _conversations),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Instagram Search Input
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search messages...',
                hintStyle: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 13.5,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: Icon(
                          Icons.close_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                          size: 18,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF262626)
                    : const Color(0xFFEFEFEF),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: theme.colorScheme.primary,
                    width: 1.2,
                  ),
                ),
              ),
            ),
          ),

          // Messages List Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Text(
                  'Messages',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const Spacer(),
                Text(
                  'Requests',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: plotPostTextAccent(
                      context,
                      theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Conversations List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    color: theme.colorScheme.primary,
                    onRefresh: _load,
                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [_emptyOrError(theme)],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final conv = filtered[index];
                              return _buildConversationTile(
                                conv,
                                theme,
                                isDark,
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _emptyOrError(ThemeData theme) {
    final hasError = _error != null;
    final searching = _searchQuery.trim().isNotEmpty;
    final title = hasError
        ? 'Could not load messages'
        : (searching ? 'No messages found' : 'No messages yet');
    final message = hasError
        ? _error!
        : (searching
              ? 'Try another name or word.'
              : 'Chats with sellers and buyers will show up here.');
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 80, 24, 24),
      child: Column(
        children: [
          Icon(
            hasError
                ? Icons.cloud_off_rounded
                : Icons.chat_bubble_outline_rounded,
            size: 46,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildConversationTile(
    Conversation conv,
    ThemeData theme,
    bool isDark,
  ) {
    return InkWell(
      onTap: () => _openChat(conv),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Row(
          children: [
            // User Avatar with Online Dot
            Stack(
              children: [
                CircleAvatar(
                  radius: 25,
                  backgroundColor: isDark
                      ? const Color(0xFF262626)
                      : const Color(0xFFEFEFEF),
                  child: Text(
                    conv.userAvatarInitials,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                if (conv.isOnline)
                  Positioned(
                    right: 1,
                    bottom: 1,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.scaffoldBackgroundColor,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            // Message Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    conv.userName,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: conv.isUnread
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${conv.lastMessage} • ${conv.timeAgo}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: conv.isUnread
                          ? FontWeight.w700
                          : FontWeight.w400,
                      color: conv.isUnread
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (conv.unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                constraints: const BoxConstraints(minWidth: 20),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  conv.unreadCount > 99 ? '99+' : '${conv.unreadCount}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onPrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class NewMessageScreen extends StatefulWidget {
  const NewMessageScreen({super.key, required this.recipients});

  final List<Conversation> recipients;

  @override
  State<NewMessageScreen> createState() => _NewMessageScreenState();
}

class _NewMessageScreenState extends State<NewMessageScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _startConversation(Conversation recipient) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          chatId: recipient.id.isEmpty ? null : recipient.id,
          recipientUserId: recipient.otherUserId,
          userName: recipient.userName,
          userInitials: recipient.userAvatarInitials,
          post: recipient.post,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _query.trim().toLowerCase();
    final recipients = widget.recipients
        .where((recipient) => recipient.userName.toLowerCase().contains(query))
        .toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'New message',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        titleSpacing: 0,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search people',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Suggested',
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: recipients.isEmpty
                ? Center(
                    child: Text(
                      'No people found',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.builder(
                    itemCount: recipients.length,
                    itemBuilder: (context, index) {
                      final recipient = recipients[index];
                      return ListTile(
                        onTap: () => _startConversation(recipient),
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primary.withValues(
                            alpha: 0.12,
                          ),
                          child: Text(
                            recipient.userAvatarInitials,
                            style: TextStyle(
                              color: plotPostTextAccent(
                                context,
                                theme.colorScheme.primary,
                              ),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        title: Text(
                          recipient.userName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          recipient.post?.shortLocation ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: recipient.isOnline
                            ? const Icon(
                                Icons.circle,
                                size: 9,
                                color: Color(0xFF10B981),
                              )
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
