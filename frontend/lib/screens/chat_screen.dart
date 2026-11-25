import 'dart:async';

import 'package:flutter/material.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../widgets/safety_actions.dart';
import 'property_details_screen.dart';
import '../widgets/email_verification.dart';

class ChatMessage {
  ChatMessage({
    required this.text,
    required this.isMe,
    required this.time,
    this.id,
  });

  final String? id;
  final String text;
  final bool isMe;
  final String time;

  /// One message from GET /api/chats/:id/messages: { _id, text, fromMe,
  /// sentAt }. Older shapes (sender / createdAt) still work.
  factory ChatMessage.fromJson(
    Map<String, dynamic> json, [
    String currentUserId = '',
  ]) {
    final sender = json['sender'] is Map<String, dynamic>
        ? PropertyPost.idOf(json['sender'] as Map<String, dynamic>) ?? ''
        : json['sender']?.toString() ?? json['senderId']?.toString() ?? '';
    final isMe = json['fromMe'] is bool
        ? json['fromMe'] as bool
        : (currentUserId.isNotEmpty && sender == currentUserId);
    final sentAt =
        json['sentAt']?.toString() ??
        json['createdAt']?.toString() ??
        json['time']?.toString() ??
        '';
    return ChatMessage(
      id: PropertyPost.idOf(json),
      text: json['text']?.toString() ?? '',
      isMe: isMe,
      time: _formatTime(sentAt),
    );
  }

  static String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return 'Just now';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final local = dt.toLocal();
    final hour = local.hour > 12 ? local.hour - 12 : (local.hour == 0 ? 12 : local.hour);
    final minute = local.minute.toString().padLeft(2, '0');
    final ampm = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $ampm';
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.userName,
    required this.userInitials,
    this.isOnline = false,
    this.post,
    this.initialMessage = '',
    this.recipientUserId,
    this.chatId,
  });

  final String userName;
  final String userInitials;

  /// Shows "Active now" only when true. The server has no online or
  /// last-seen status yet, so the app's screens pass false.
  final bool isOnline;
  final PropertyPost? post;

  /// Only used when there's no chat on the server (no chat id and no
  /// recipient).
  final String initialMessage;

  /// The person to chat with. Opens (or starts) the chat when [chatId] isn't
  /// known yet.
  final String? recipientUserId;
  final String? chatId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _inputController = TextEditingController();
  final List<ChatMessage> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  bool _canMessage = true;
  bool _blockedByMe = false;
  String? _error;
  String? _activeChatId;
  Timer? _pollTimer;
  bool _polling = false;

  bool get _isServerChat =>
      _activeChatId != null || widget.recipientUserId != null;

  @override
  void initState() {
    super.initState();
    _activeChatId = widget.chatId;
    _initChat();
  }

  Future<void> _initChat() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    if (!_isServerChat) {
      if (widget.initialMessage.isNotEmpty && _messages.isEmpty) {
        _messages.add(
          ChatMessage(text: widget.initialMessage, isMe: false, time: 'Just now'),
        );
      }
      setState(() => _isLoading = false);
      return;
    }

    if (_activeChatId == null) {
      final opened = await _openChat();
      if (!mounted) return;
      if (opened != null) {
        setState(() {
          _isLoading = false;
          _error = opened;
        });
        return;
      }
    }

    final error = await _fetchMessages();
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _error = error;
    });
    if (error == null) {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(
        const Duration(seconds: 4),
        (_) => _fetchNewMessages(),
      );
    }
  }

  /// POST /api/chats { userId, postId }. Returns an error message, or null.
  Future<String?> _openChat() async {
    final recipient = widget.recipientUserId;
    if (recipient == null) return 'This chat is not available.';
    final res = await ApiService.startChat(recipient, postId: widget.post?.id);
    final chat = res['chat'];
    if (res['success'] == true && chat is Map<String, dynamic>) {
      _activeChatId = PropertyPost.idOf(chat);
      if (_activeChatId != null) return null;
    }
    return res['message']?.toString() ?? 'Could not open the chat.';
  }

  /// The latest messages. Returns an error message, or null.
  Future<String?> _fetchMessages() async {
    final chatId = _activeChatId;
    if (chatId == null) return 'Could not open the chat.';
    final res = await ApiService.getChatMessages(chatId);
    if (res['success'] != true || res['messages'] is! List) {
      return res['message']?.toString() ?? 'Could not load messages.';
    }
    final list = (res['messages'] as List)
        .whereType<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .toList();
    if (mounted) {
      setState(() {
        _messages
          ..clear()
          ..addAll(list);
        _canMessage = res['canMessage'] != false;
        _blockedByMe = res['blockedByMe'] == true;
      });
    }
    ApiService.markChatRead(chatId);
    return null;
  }

  /// Checks for messages newer than the last one shown (every few seconds).
  Future<void> _fetchNewMessages() async {
    final chatId = _activeChatId;
    if (chatId == null || _polling || !mounted) return;
    final lastId = _messages.isEmpty ? null : _messages.last.id;
    if (lastId == null) {
      await _fetchMessages();
      return;
    }
    _polling = true;
    try {
      final res = await ApiService.getChatMessages(chatId, afterId: lastId);
      if (!mounted || res['success'] != true || res['messages'] is! List) return;
      final fresh = (res['messages'] as List)
          .whereType<Map<String, dynamic>>()
          .map(ChatMessage.fromJson)
          .toList();
      final known = _messages.map((m) => m.id).toSet();
      final added = fresh.where((m) => !known.contains(m.id)).toList();
      setState(() {
        _messages.addAll(added);
        _canMessage = res['canMessage'] != false;
        _blockedByMe = res['blockedByMe'] == true;
      });
      if (added.any((m) => !m.isMe)) ApiService.markChatRead(chatId);
    } finally {
      _polling = false;
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _inputController.dispose();
    super.dispose();
  }

  void _showError(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _sendMessage() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isSending) return;

    if (!_isServerChat) {
      // Help Center preview chat: nothing is sent anywhere yet.
      _inputController.clear();
      setState(() {
        _messages.add(ChatMessage(text: text, isMe: true, time: 'Just now'));
      });
      return;
    }

    // Chats are for confirmed accounts.
    if (!await ensureEmailVerified(context) || !mounted) return;

    setState(() => _isSending = true);
    _inputController.clear();

    String? error;
    if (_activeChatId == null) error = await _openChat();
    final chatId = _activeChatId;
    if (error == null && chatId != null) {
      // The first message from a property page carries the property card.
      final aboutPost = _messages.isEmpty ? widget.post?.id : null;
      final res = await ApiService.sendChatMessage(chatId, text, postId: aboutPost);
      if (res['success'] == true) {
        await _fetchNewMessages();
      } else {
        error = res['message']?.toString() ?? 'Message not sent. Please try again.';
      }
    }

    if (!mounted) return;
    setState(() => _isSending = false);
    if (error != null) {
      // Keep what they typed so they can try again.
      if (_inputController.text.isEmpty) _inputController.text = text;
      _showError(error);
    }
  }

  /// ⋮ menu: Report or Block / Unblock the other person.
  Future<void> _onMenu(String action) async {
    final userId = widget.recipientUserId;
    if (userId == null) return;
    if (action == 'report') {
      await reportPerson(context, userId: userId, name: widget.userName);
    } else if (action == 'block') {
      final done = await blockPerson(context, userId: userId, name: widget.userName);
      if (done && mounted) {
        setState(() {
          _blockedByMe = true;
          _canMessage = false;
        });
      }
    } else if (action == 'unblock') {
      final done = await unblockPerson(context, userId: userId, name: widget.userName);
      if (done && mounted) {
        setState(() => _blockedByMe = false);
        _fetchNewMessages();
      }
    }
  }

  void _openPost() {
    final post = widget.post;
    if (post == null) return;
    final id = post.id;
    if (id != null) {
      openPostById(context, id, fallbackLocation: 'Kozhikode');
    } else {
      openPostDetails(context, post, fallbackLocation: 'Kozhikode');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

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
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: isDark
                  ? const Color(0xFF262626)
                  : const Color(0xFFEFEFEF),
              child: Text(
                widget.userInitials,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.userName,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                // No last-seen from the server yet, so nothing is shown
                // unless the person is known to be online.
                if (widget.isOnline)
                  Text(
                    'Active now',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          if (widget.recipientUserId != null)
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: _onMenu,
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'report',
                  child: ListTile(
                    leading: Icon(Icons.flag_outlined),
                    title: Text('Report'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: _blockedByMe ? 'unblock' : 'block',
                  child: ListTile(
                    leading: const Icon(Icons.block_rounded),
                    title: Text(_blockedByMe ? 'Unblock' : 'Block'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Property Card Reference Banner if chatting about a post
          if (widget.post != null)
            InkWell(
              onTap: _openPost,
              child: Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: widget.post!.color,
                      ),
                      child: const Icon(
                        Icons.home_work_outlined,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.post!.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.post!.price.isNotEmpty
                                ? widget.post!.price
                                : 'Tap to view details',
                            style: TextStyle(
                              fontSize: 11,
                              color: plotPostTextAccent(
                                context,
                                theme.colorScheme.primary,
                              ),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),

          // Messages List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: _initChat,
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                : _messages.isEmpty
                    ? Center(
                        child: Text(
                          'No messages yet. Say hello!',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      )
                    : ListView.builder(
                        // Newest at the bottom, and the list opens there.
                        reverse: true,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final msg = _messages[_messages.length - 1 - index];
                          return Align(
                            alignment: msg.isMe
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              constraints: BoxConstraints(
                                maxWidth: MediaQuery.of(context).size.width * 0.72,
                              ),
                              decoration: BoxDecoration(
                                color: msg.isMe
                                    ? theme.colorScheme.primary
                                    : (isDark
                                          ? const Color(0xFF262626)
                                          : const Color(0xFFEFEFEF)),
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(18),
                                  topRight: const Radius.circular(18),
                                  bottomLeft: Radius.circular(msg.isMe ? 18 : 4),
                                  bottomRight: Radius.circular(msg.isMe ? 4 : 18),
                                ),
                              ),
                              child: Text(
                                msg.text,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.3,
                                  color: msg.isMe
                                      ? theme.colorScheme.onPrimary
                                      : theme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),

          // Chat Input Bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF262626)
                            : const Color(0xFFEFEFEF),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _inputController,
                              enabled: _canMessage,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _sendMessage(),
                              decoration: InputDecoration(
                                hintText: _canMessage
                                    ? 'Message...'
                                    : (_blockedByMe
                                          ? 'You blocked this person.'
                                          : "You can't message this person."),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Send message',
                            icon: Icon(
                              Icons.send_rounded,
                              size: 18,
                              color: theme.colorScheme.primary,
                            ),
                            onPressed: _canMessage && !_isSending
                                ? _sendMessage
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
