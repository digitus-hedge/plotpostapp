import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/enquiry.dart';
import '../models/property_post.dart';
import '../services/api_service.dart';
import 'chat_screen.dart';
import 'property_details_screen.dart';

class InquiryItem {
  const InquiryItem({
    required this.id,
    required this.buyerName,
    required this.buyerPhone,
    required this.buyerEmail,
    required this.message,
    required this.preferredContact,
    required this.timeAgo,
    required this.postTitle,
    this.post,
    this.buyerUserId,
    this.isUnread = false,
  });

  final String id;
  final String buyerName;
  final String buyerPhone;
  final String buyerEmail;
  final String message;
  final String preferredContact;
  final String timeAgo;
  final String postTitle;

  /// Short copy of the property; null when it was deleted.
  final PropertyPost? post;

  /// The buyer's account (null when they sent it without one: no chat).
  final String? buyerUserId;
  final bool isUnread;

  factory InquiryItem.fromEnquiry(Enquiry enquiry) => InquiryItem(
    id: enquiry.id,
    buyerName: enquiry.name,
    buyerPhone: enquiry.phone,
    buyerEmail: enquiry.email,
    message: enquiry.message,
    preferredContact: enquiry.contactMethod,
    timeAgo: PropertyPost.timeAgo(enquiry.sentAt?.toIso8601String()),
    postTitle: enquiry.postTitle,
    post: enquiry.post,
    buyerUserId: enquiry.buyerUserId,
    isUnread: enquiry.isUnread,
  );

  InquiryItem markedRead() => InquiryItem(
    id: id,
    buyerName: buyerName,
    buyerPhone: buyerPhone,
    buyerEmail: buyerEmail,
    message: message,
    preferredContact: preferredContact,
    timeAgo: timeAgo,
    postTitle: postTitle,
    post: post,
    buyerUserId: buyerUserId,
  );
}

class InquiriesScreen extends StatefulWidget {
  const InquiriesScreen({super.key});

  @override
  State<InquiriesScreen> createState() => _InquiriesScreenState();
}

class _InquiriesScreenState extends State<InquiriesScreen> {
  String _activeFilter = 'All';

  /// 'Received' (Buyer Inquiries on your posts) or 'Sent' (yours).
  String _tab = 'Received';

  List<InquiryItem> _inquiries = [];
  int _page = 1;
  bool _hasMore = false;
  int _total = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;

  List<Enquiry> _sent = [];
  bool _sentLoaded = false;
  bool _sentLoading = false;
  String? _sentError;

  @override
  void initState() {
    super.initState();
    _loadReceived();
  }

  bool get _unreadOnly => _activeFilter == 'Unread';

  String? get _method => _activeFilter == 'All' || _activeFilter == 'Unread'
      ? null
      : _activeFilter;

  /// First page of received inquiries for the current filter.
  Future<void> _loadReceived() async {
    if (!await ApiService.isLoggedIn()) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Log in to see inquiries from buyers.';
      });
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final filter = _activeFilter;
    final res = await ApiService.getReceivedEnquiries(
      unreadOnly: _unreadOnly,
      method: _method,
    );
    if (!mounted || filter != _activeFilter) return; // filter changed meanwhile
    setState(() {
      _isLoading = false;
      if (res['success'] == true) {
        _inquiries = _itemsOf(res);
        _page = 1;
        _hasMore = res['hasMore'] == true;
        _total = res['total'] is num
            ? (res['total'] as num).toInt()
            : _inquiries.length;
      } else {
        _inquiries = [];
        _error = res['message']?.toString() ?? 'Could not load inquiries.';
      }
    });
  }

  Future<void> _loadMoreReceived() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;
    setState(() => _isLoadingMore = true);
    final filter = _activeFilter;
    final res = await ApiService.getReceivedEnquiries(
      page: _page + 1,
      unreadOnly: _unreadOnly,
      method: _method,
    );
    if (!mounted) return;
    setState(() {
      _isLoadingMore = false;
      if (filter != _activeFilter) return;
      if (res['success'] == true) {
        final known = _inquiries.map((i) => i.id).toSet();
        _inquiries = [
          ..._inquiries,
          ..._itemsOf(res).where((i) => !known.contains(i.id)),
        ];
        _page += 1;
        _hasMore = res['hasMore'] == true;
      }
    });
    if (res['success'] != true)
      _message(res['message']?.toString() ?? 'Could not load more.');
  }

  List<InquiryItem> _itemsOf(Map<String, dynamic> res) {
    final rows = res['enquiries'];
    if (rows is! List) return [];
    return rows
        .whereType<Map<String, dynamic>>()
        .map(Enquiry.fromJson)
        .where((e) => e.id.isNotEmpty)
        .map(InquiryItem.fromEnquiry)
        .toList();
  }

  Future<void> _loadSent() async {
    if (!await ApiService.isLoggedIn()) {
      if (!mounted) return;
      setState(() => _sentError = 'Log in to see the inquiries you sent.');
      return;
    }
    setState(() {
      _sentLoading = true;
      _sentError = null;
    });
    final res = await ApiService.getSentEnquiries();
    if (!mounted) return;
    setState(() {
      _sentLoading = false;
      if (res['success'] == true && res['enquiries'] is List) {
        _sent = (res['enquiries'] as List)
            .whereType<Map<String, dynamic>>()
            .map(Enquiry.fromJson)
            .toList();
        _sentLoaded = true;
      } else {
        _sentError =
            res['message']?.toString() ?? 'Could not load your inquiries.';
      }
    });
  }

  void _switchTab(String tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    if (tab == 'Sent' && !_sentLoaded && !_sentLoading) _loadSent();
  }

  void _setFilter(String filter) {
    if (filter == _activeFilter) return;
    setState(() => _activeFilter = filter);
    _loadReceived();
  }

  /// Opening or acting on an inquiry means the seller has seen it.
  void _markRead(InquiryItem inquiry) {
    if (!inquiry.isUnread) return;
    setState(() {
      _inquiries = _inquiries
          .map((i) => i.id == inquiry.id ? i.markedRead() : i)
          .toList();
    });
    ApiService.markEnquiryRead(inquiry.id);
  }

  void _openProperty(PropertyPost? post) {
    final id = post?.id;
    if (id == null) {
      _message('This property is no longer available.');
      return;
    }
    openPostById(context, id, fallbackLocation: 'Kozhikode');
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _callBuyer(String phone) async {
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return;
    try {
      final opened = await launchUrl(Uri(scheme: 'tel', path: digits));
      if (!opened) _message('Could not open phone app.');
    } catch (_) {
      _message('Could not open phone app.');
    }
  }

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    _message('$label copied to clipboard.');
  }

  void _openChat(InquiryItem inquiry) {
    final buyerId = inquiry.buyerUserId;
    if (buyerId == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          recipientUserId: buyerId,
          userName: inquiry.buyerName,
          userInitials: _initials(inquiry.buyerName, 'B'),
          post: inquiry.post,
        ),
      ),
    );
  }

  static String _initials(String name, String fallback) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return fallback;
    return parts.map((part) => part[0]).take(2).join().toUpperCase();
  }

  Widget _chip(
    String label,
    bool isSelected,
    ValueChanged<bool> onSelected,
    ThemeData theme,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        selectedColor: theme.colorScheme.primary.withValues(alpha: 0.18),
        backgroundColor: isDark
            ? const Color(0xFF242424)
            : const Color(0xFFF1F5F9),
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          color: isSelected
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurface,
        ),
        side: BorderSide(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.4)
              : (isDark ? const Color(0xFF2E2E2E) : const Color(0xFFE2E8F0)),
          width: 0.8,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        onSelected: onSelected,
      ),
    );
  }

  /// Spinner, error with Retry, or an empty message, inside a scrollable so
  /// pull to refresh still works.
  Widget _status(
    ThemeData theme, {
    required IconData icon,
    required String title,
    String? message,
    VoidCallback? onRetry,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 70, 24, 24),
          child: Column(
            children: [
              Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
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
              if (message != null) ...[
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (onRetry != null) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _receivedList(ThemeData theme, bool isDark) {
    final Widget child;
    if (_isLoading) {
      child = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      child = _status(
        theme,
        icon: Icons.cloud_off_rounded,
        title: 'Could not load inquiries',
        message: _error,
        onRetry: _loadReceived,
      );
    } else if (_inquiries.isEmpty) {
      child = _status(
        theme,
        icon: Icons.mark_email_unread_outlined,
        title: _activeFilter == 'All'
            ? 'No inquiries yet'
            : 'No inquiries found',
        message: _activeFilter == 'All'
            ? 'When buyers tap Show Interest on your listings, they appear here.'
            : 'Try another filter.',
      );
    } else {
      child = NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollUpdateNotification &&
              notification.metrics.extentAfter < 300) {
            _loadMoreReceived();
          }
          return false;
        },
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          itemCount: _inquiries.length + (_isLoadingMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index >= _inquiries.length) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ),
              );
            }
            return _buildInquiryCard(_inquiries[index], theme, isDark);
          },
        ),
      );
    }
    return RefreshIndicator(
      color: theme.colorScheme.primary,
      onRefresh: _loadReceived,
      child: child,
    );
  }

  Widget _sentList(ThemeData theme, bool isDark) {
    final Widget child;
    if (_sentLoading && !_sentLoaded) {
      child = const Center(child: CircularProgressIndicator());
    } else if (_sentError != null) {
      child = _status(
        theme,
        icon: Icons.cloud_off_rounded,
        title: 'Could not load your inquiries',
        message: _sentError,
        onRetry: _loadSent,
      );
    } else if (_sent.isEmpty) {
      child = _status(
        theme,
        icon: Icons.outbox_outlined,
        title: 'No inquiries sent yet',
        message: 'Tap Show Interest on a listing to contact the seller.',
      );
    } else {
      child = ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        itemCount: _sent.length,
        itemBuilder: (context, index) =>
            _buildSentCard(_sent[index], theme, isDark),
      );
    }
    return RefreshIndicator(
      color: theme.colorScheme.primary,
      onRefresh: _loadSent,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final filters = ['All', 'Unread', 'Phone call', 'WhatsApp'];
    final isReceived = _tab == 'Received';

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
          'Buyer Inquiries',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Filter Chips Row
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Received | Sent
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: ['Received', 'Sent']
                        .map(
                          (tab) => _chip(
                            tab,
                            _tab == tab,
                            (_) => _switchTab(tab),
                            theme,
                            isDark,
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  isReceived
                      ? '$_total total buyer leads received'
                      : '${_sent.length} inquiries you sent',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (isReceived) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 34,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: filters
                          .map(
                            (filter) => _chip(
                              filter,
                              _activeFilter == filter,
                              (_) => _setFilter(filter),
                              theme,
                              isDark,
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Inquiries Feed
          Expanded(
            child: isReceived
                ? _receivedList(theme, isDark)
                : _sentList(theme, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildInquiryCard(InquiryItem inquiry, ThemeData theme, bool isDark) {
    final initials = _initials(inquiry.buyerName, 'B');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Buyer Info Header
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: isDark
                    ? const Color(0xFF262626)
                    : const Color(0xFFEFEFEF),
                child: Text(
                  initials,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          inquiry.buyerName,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (inquiry.isUnread) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'NEW',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Prefers: ${inquiry.preferredContact} • ${inquiry.timeAgo}',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Inquiry Message
          Container(
            padding: const EdgeInsets.all(12),
            child: Text(
              inquiry.message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Attached Property Reference Bar
          _propertyBar(
            theme,
            post: inquiry.post,
            title: inquiry.postTitle,
            onTap: () {
              _markRead(inquiry);
              _openProperty(inquiry.post);
            },
          ),

          const SizedBox(height: 12),

          // Action Buttons: Call, Chat, Copy Phone
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: FilledButton.icon(
                    onPressed: () {
                      _markRead(inquiry);
                      _callBuyer(inquiry.buyerPhone);
                    },
                    icon: const Icon(Icons.phone_rounded, size: 16),
                    label: const Text('Call'),
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
              // Chat only works with buyers who have an account.
              if (inquiry.buyerUserId != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 36,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        _markRead(inquiry);
                        _openChat(inquiry);
                      },
                      icon: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 16,
                      ),
                      label: const Text('Reply'),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        textStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Copy phone number',
                icon: const Icon(Icons.copy_rounded, size: 18),
                onPressed: () {
                  _markRead(inquiry);
                  _copy(inquiry.buyerPhone, 'Phone number');
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The property an inquiry is about. Deleted posts show their old title.
  Widget _propertyBar(
    ThemeData theme, {
    required PropertyPost? post,
    required String title,
    required VoidCallback onTap,
  }) {
    final gone = post == null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                color: post?.color ?? theme.colorScheme.outlineVariant,
              ),
              child: const Icon(
                Icons.home_work_outlined,
                size: 18,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                post == null
                    ? '$title (removed)'
                    : (post.title.isEmpty ? title : post.title),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: gone
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
            if (!gone)
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }

  /// An inquiry you sent: who to, its status, your message and the property.
  Widget _buildSentCard(Enquiry enquiry, ThemeData theme, bool isDark) {
    final seller = enquiry.seller.isEmpty ? 'the seller' : enquiry.seller;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: isDark
                    ? const Color(0xFF262626)
                    : const Color(0xFFEFEFEF),
                child: Text(
                  _initials(enquiry.seller, 'S'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'To $seller',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${enquiry.status} • ${PropertyPost.timeAgo(enquiry.sentAt?.toIso8601String())}',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            child: Text(
              enquiry.message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 10),
          _propertyBar(
            theme,
            post: enquiry.post,
            title: enquiry.postTitle,
            onTap: () => _openProperty(enquiry.post),
          ),
        ],
      ),
    );
  }
}
