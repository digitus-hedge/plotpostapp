import 'package:flutter/material.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import 'inquiries_screen.dart';
import 'property_details_screen.dart';
import 'seller_profile_screen.dart';

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.userName,
    required this.userAvatarInitials,
    required this.actionText,
    required this.timeAgo,
    required this.section,
    this.type = '',
    this.post,
    this.postId,
    this.actorId,
    this.hasActionButton = false,
    this.actionButtonLabel = 'View',
    this.isUnread = false,
  });

  final String id;
  final String userName;
  final String userAvatarInitials;
  final String actionText;
  final String timeAgo;
  final String section; // 'Today', 'Yesterday', 'This Week', 'Earlier'

  /// like, comment, follow or enquiry.
  final String type;

  /// A short copy of the post (title and photo only). Tapping fetches the
  /// full post by [postId].
  final PropertyPost? post;
  final String? postId;

  /// The person (first one, for grouped rows). Used by Follow back.
  final String? actorId;
  final bool hasActionButton;
  final String actionButtonLabel;
  final bool isUnread;

  /// One row from GET /api/notifications. Missing fields never crash.
  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final type = json['type']?.toString() ?? '';
    final actors = json['actors'] is List
        ? (json['actors'] as List).whereType<Map<String, dynamic>>().toList()
        : <Map<String, dynamic>>[];
    final first = actors.isNotEmpty ? actors.first : null;
    final count = json['count'] is num
        ? (json['count'] as num).toInt()
        : actors.length;
    final others = count - 1;

    final typedName = json['actorName']?.toString().trim() ?? '';
    final accountName = first?['name']?.toString().trim() ?? '';
    final name = type == 'enquiry'
        ? (typedName.isNotEmpty ? typedName : accountName)
        : (accountName.isNotEmpty ? accountName : typedName);
    final userName = type == 'moderation' || type == 'listing'
        ? 'PlotPost'
        : (name.isEmpty ? 'Someone' : name);

    final postJson = json['post'] is Map<String, dynamic>
        ? json['post'] as Map<String, dynamic>
        : null;
    final post = postJson == null ? null : PropertyPost.fromJson(postJson);
    final title = post == null || post.title.isEmpty
        ? 'your post'
        : '"${post.title}"';
    final preview = json['preview']?.toString().trim() ?? '';
    final andOthers = others > 0
        ? 'and $others ${others == 1 ? 'other' : 'others'} '
        : '';

    final String action;
    var label = 'View';
    var hasButton = false;
    switch (type) {
      case 'like':
        action = '${andOthers}liked $title.';
      case 'comment':
        action = preview.isEmpty
            ? '${andOthers}commented on $title.'
            : '${andOthers}commented on $title: $preview';
      case 'follow':
        action = 'started following you.';
        hasButton = first != null;
        label = json['isFollowing'] == true ? 'Following' : 'Follow back';
      case 'enquiry':
        action = preview.isEmpty
            ? 'is interested in $title.'
            : 'is interested in $title: $preview';
        hasButton = true;
        label = 'Reply';
      case 'moderation':
        // PlotPost removed your listing or comment; preview is the reason.
        final what = json['commentId'] != null
            ? 'your comment on $title'
            : 'your listing $title';
        action = preview.isEmpty
            ? 'removed $what.'
            : 'removed $what. Reason: $preview';
      case 'listing':
        // Your listing expires in 3 days, or has expired.
        action = 'reminder: your listing $title. $preview';
        hasButton = post?.id != null;
        label = 'Renew';
      default:
        action = preview;
    }

    final at = DateTime.tryParse(json['at']?.toString() ?? '');
    return NotificationItem(
      id: PropertyPost.idOf(json) ?? '',
      userName: userName,
      userAvatarInitials: _initials(userName),
      actionText: action,
      timeAgo: PropertyPost.timeAgo(json['at']?.toString()),
      section: _sectionOf(at),
      type: type,
      post: post,
      postId: post?.id,
      actorId: PropertyPost.idOf(first),
      hasActionButton: hasButton,
      actionButtonLabel: label,
      isUnread: json['isNew'] == true,
    );
  }

  NotificationItem copyWith({bool? isUnread, String? actionButtonLabel}) {
    return NotificationItem(
      id: id,
      userName: userName,
      userAvatarInitials: userAvatarInitials,
      actionText: actionText,
      timeAgo: timeAgo,
      section: section,
      type: type,
      post: post,
      postId: postId,
      actorId: actorId,
      hasActionButton: hasActionButton,
      actionButtonLabel: actionButtonLabel ?? this.actionButtonLabel,
      isUnread: isUnread ?? this.isUnread,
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

  static String _sectionOf(DateTime? at) {
    if (at == null) return 'Earlier';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final local = at.toLocal();
    final day = DateTime(local.year, local.month, local.day);
    final daysAgo = today.difference(day).inDays;
    if (daysAgo <= 0) return 'Today';
    if (daysAgo == 1) return 'Yesterday';
    if (daysAgo < 7) return 'This Week';
    return 'Earlier';
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<NotificationItem> _notifications = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int _page = 1;
  String? _error;
  final Set<String> _followBusy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// First page (also used by pull to refresh and Retry).
  Future<void> _load() async {
    if (!await ApiService.isLoggedIn()) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Log in to see your notifications.';
      });
      return;
    }
    setState(() {
      if (_notifications.isEmpty) _isLoading = true;
      _error = null;
    });
    final result = await ApiService.getNotifications(page: 1);
    if (!mounted) return;
    if (result['success'] != true) {
      setState(() {
        _isLoading = false;
        // Keep what's already shown; only an empty screen shows the error.
        if (_notifications.isEmpty) {
          _error = result['message']?.toString() ??
              'Could not load notifications.';
        }
      });
      if (_notifications.isNotEmpty) _showMessage(result['message']);
      return;
    }
    setState(() {
      _notifications = _itemsOf(result);
      _page = 1;
      _hasMore = result['hasMore'] == true;
      _isLoading = false;
    });
    // The list has been seen: the bell goes back to zero. Rows stay
    // highlighted while this screen is open.
    ApiService.markNotificationsSeen(result['serverTime']?.toString());
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;
    setState(() => _isLoadingMore = true);
    final result = await ApiService.getNotifications(page: _page + 1);
    if (!mounted) return;
    setState(() {
      _isLoadingMore = false;
      if (result['success'] == true) {
        final seen = _notifications.map((n) => n.id).toSet();
        _notifications = [
          ..._notifications,
          ..._itemsOf(result).where((n) => !seen.contains(n.id)),
        ];
        _page += 1;
        _hasMore = result['hasMore'] == true;
      }
    });
    if (result['success'] != true) _showMessage(result['message']);
  }

  List<NotificationItem> _itemsOf(Map<String, dynamic> result) {
    final rows = result['notifications'];
    if (rows is! List) return [];
    return rows
        .whereType<Map<String, dynamic>>()
        .map(NotificationItem.fromJson)
        .toList();
  }

  void _showMessage(Object? message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message?.toString() ?? 'Something went wrong.')),
      );
  }

  void _markRead(NotificationItem item) {
    if (!item.isUnread) return;
    setState(() {
      _notifications = _notifications
          .map((n) => n.id == item.id ? n.copyWith(isUnread: false) : n)
          .toList();
    });
  }

  void _openPost(NotificationItem item) {
    final postId = item.postId;
    if (postId == null) return;
    openPostById(context, postId, fallbackLocation: 'Kozhikode');
  }

  /// "Renew" on an expiry reminder: shows the listing for another 90 days.
  Future<void> _renew(NotificationItem item) async {
    final postId = item.postId;
    if (postId == null || _followBusy.contains(item.id)) return;
    setState(() => _followBusy.add(item.id));
    final result = await ApiService.renewPost(postId);
    if (!mounted) return;
    setState(() {
      _followBusy.remove(item.id);
      // The reminder is done: take it off the list.
      if (result['success'] == true) {
        _notifications = _notifications.where((n) => n.id != item.id).toList();
      }
    });
    _showMessage(result['message']);
  }

  void _openInquiries() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const InquiriesScreen()),
    );
  }

  Future<void> _toggleFollowBack(NotificationItem item) async {
    final userId = item.actorId;
    if (userId == null || _followBusy.contains(item.id)) return;
    final follow = item.actionButtonLabel != 'Following';
    setState(() => _followBusy.add(item.id));
    final ok = await ApiService.toggleFollow(userId, follow);
    if (!mounted) return;
    setState(() {
      _followBusy.remove(item.id);
      if (ok) {
        _notifications = _notifications
            .map(
              (n) => n.actorId == userId && n.type == 'follow'
                  ? n.copyWith(
                      actionButtonLabel: follow ? 'Following' : 'Follow back',
                    )
                  : n,
            )
            .toList();
      }
    });
    if (!ok) _showMessage('Could not update. Please try again.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final sections = ['Today', 'Yesterday', 'This Week', 'Earlier'];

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
          'Notifications',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              color: theme.colorScheme.primary,
              onRefresh: _load,
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollUpdateNotification &&
                      notification.metrics.extentAfter < 300) {
                    _loadMore();
                  }
                  return false;
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  children: [
                    if (_error != null)
                      _StatusMessage(
                        icon: Icons.cloud_off_rounded,
                        title: 'Could not load notifications',
                        message: _error!,
                        onRetry: _load,
                      )
                    else if (_notifications.isEmpty)
                      const _StatusMessage(
                        icon: Icons.notifications_none_rounded,
                        title: 'No notifications yet',
                        message:
                            'Likes, comments, new followers and buyer inquiries will show up here.',
                      ),
                    ...sections.map((sectionName) {
                      final items = _notifications
                          .where((item) => item.section == sectionName)
                          .toList();

                      if (items.isEmpty) return const SizedBox.shrink();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              sectionName,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          ...items.map(
                            (item) =>
                                _buildNotificationTile(item, theme, isDark),
                          ),
                          const SizedBox(height: 8),
                        ],
                      );
                    }),
                    if (_isLoadingMore)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(
                          child: SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildNotificationTile(
    NotificationItem item,
    ThemeData theme,
    bool isDark,
  ) {
    return InkWell(
      onTap: () {
        _markRead(item);
        if (item.type == 'follow') {
          // A new follower: open their profile.
          final userId = item.actorId;
          if (userId != null && userId.isNotEmpty) {
            openSellerProfile(context, userId: userId, name: item.userName);
          }
          return;
        }
        _openPost(item);
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            // User Avatar with Story Ring / Initial
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: item.isUnread
                    ? const LinearGradient(
                        colors: [
                          Color(0xFF60A5FA),
                          Color(0xFF1E40AF),
                          Color(0xFF000000),
                        ],
                      )
                    : null,
                color: item.isUnread
                    ? null
                    : (isDark
                          ? const Color(0xFF262626)
                          : const Color(0xFFDBDBDB)),
              ),
              child: CircleAvatar(
                radius: 21,
                backgroundColor: isDark
                    ? const Color(0xFF1E1E1E)
                    : const Color(0xFFEFEFEF),
                child: Text(
                  item.userAvatarInitials,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            // Text Content
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${item.userName} ',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    TextSpan(
                      text: item.actionText,
                      style: TextStyle(
                        fontWeight: FontWeight.w400,
                        fontSize: 13,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    TextSpan(
                      text: '  ${item.timeAgo}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            // Right Side Action Button or Thumbnail
            if (item.hasActionButton)
              SizedBox(
                height: 32,
                child: FilledButton(
                  onPressed: _followBusy.contains(item.id)
                      ? null
                      : () {
                          _markRead(item);
                          if (item.type == 'enquiry') {
                            _openInquiries();
                          } else if (item.type == 'listing') {
                            _renew(item);
                          } else if (item.type == 'follow') {
                            _toggleFollowBack(item);
                          } else {
                            _openPost(item);
                          }
                        },
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(item.actionButtonLabel),
                ),
              )
            else if (item.post != null)
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: item.post!.color,
                ),
                child: const Icon(
                  Icons.home_work_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Empty and error states for the list, with an optional Retry button.
class _StatusMessage extends StatelessWidget {
  const _StatusMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.onRetry,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 80, 24, 24),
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
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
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
    );
  }
}
