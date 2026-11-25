import 'package:flutter/material.dart';
import '../models/property_post.dart';
import '../services/api_service.dart';
import 'login_prompt.dart';
import 'safety_actions.dart';
import 'email_verification.dart';

void showCommentsModalSheet(BuildContext context, PropertyPost post) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => CommentsModalSheet(post: post),
  );
}

class CommentItem {
  CommentItem({
    required this.userName,
    required this.userAvatarInitials,
    required this.text,
    required this.timeAgo,
    this.id,
    this.userId,
    this.authorName = '',
    this.likes = 0,
    this.isLiked = false,
  });

  /// The comment's id and its author's account (for Report and Block).
  final String? id;
  final String? userId;

  /// The author's name without the "· Seller" label.
  final String authorName;
  final String userName;
  final String userAvatarInitials;
  final String text;
  final String timeAgo;
  int likes;
  bool isLiked;
}

class CommentsModalSheet extends StatefulWidget {
  const CommentsModalSheet({super.key, required this.post});
  final PropertyPost post;

  @override
  State<CommentsModalSheet> createState() => _CommentsModalSheetState();
}

class _CommentsModalSheetState extends State<CommentsModalSheet> {
  final TextEditingController _commentController = TextEditingController();
  final List<CommentItem> _comments = [];
  bool _isLoading = false;
  bool _isPosting = false;
  String? _error;

  /// Your account id (null for guests): your own comments have no Report.
  String? _myId;

  @override
  void initState() {
    super.initState();
    _fetchComments();
    ApiService.currentUserId().then((id) {
      if (mounted) setState(() => _myId = id);
    });
    // After blocking someone, their comments disappear.
    ApiService.blockListChanged.addListener(_fetchComments);
  }

  /// ⋯ on someone else's comment: Report comment / Block the author.
  Future<void> _commentMenu(CommentItem comment) async {
    final postId = widget.post.id;
    final commentId = comment.id;
    final authorId = comment.userId;
    if (postId == null || commentId == null) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flag_outlined, color: Color(0xFFED4956)),
              title: const Text('Report comment'),
              onTap: () => Navigator.pop(sheetContext, 'report'),
            ),
            if (authorId != null)
              ListTile(
                leading: const Icon(Icons.block_rounded, color: Color(0xFFED4956)),
                title: Text('Block ${comment.authorName}'),
                subtitle: const Text('Hide their comments, posts and messages'),
                onTap: () => Navigator.pop(sheetContext, 'block'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'report') {
      await reportComment(context, postId: postId, commentId: commentId);
    } else if (action == 'block' && authorId != null) {
      await blockPerson(context, userId: authorId, name: comment.authorName);
    }
  }

  @override
  void dispose() {
    ApiService.blockListChanged.removeListener(_fetchComments);
    _commentController.dispose();
    super.dispose();
  }

  String _formatTimeAgo(DateTime? date) {
    if (date == null) return 'Recently';
    final diff = DateTime.now().difference(date);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${(diff.inDays / 7).floor()}w ago';
  }

  /// One comment from GET /api/posts/:id/comments (or the one POST
  /// returns). Missing fields never crash.
  CommentItem _commentFrom(Map<String, dynamic> item) {
    final user = item['user'] is Map<String, dynamic>
        ? item['user'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawName = user['name']?.toString().trim() ?? '';
    final name = rawName.isEmpty ? 'PlotPost user' : rawName;
    final nameParts = name
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final initials = nameParts.length > 1
        ? '${nameParts[0][0]}${nameParts[1][0]}'.toUpperCase()
        : nameParts.first[0].toUpperCase();
    final createdAt = item['createdAt']?.toString();
    return CommentItem(
      id: PropertyPost.idOf(item),
      userId: PropertyPost.idOf(user),
      authorName: name,
      userName: item['isSeller'] == true ? '$name · Seller' : name,
      userAvatarInitials: initials,
      text: item['text']?.toString() ?? '',
      timeAgo: createdAt != null
          ? _formatTimeAgo(DateTime.tryParse(createdAt)?.toLocal())
          : 'Recently',
    );
  }

  Future<void> _fetchComments() async {
    final postId = widget.post.id;
    if (postId == null) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await ApiService.getComments(postId);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res['success'] == true && res['comments'] is List) {
        _comments
          ..clear()
          ..addAll(
            (res['comments'] as List)
                .whereType<Map<String, dynamic>>()
                .map(_commentFrom),
          );
      } else {
        _error = res['message']?.toString() ?? 'Could not load comments.';
      }
    });
  }

  Future<void> _addComment() async {
    final text = _commentController.text.trim();
    final postId = widget.post.id;
    if (text.isEmpty || _isPosting || postId == null) return;

    // Commenting needs an account.
    final loggedIn = await ensureLoggedIn(
      context,
      title: 'Log in to comment',
      message: 'Comments are posted from your PlotPost account.',
    );
    if (!loggedIn || !mounted) return;
    // Comments come from confirmed accounts.
    if (!await ensureEmailVerified(context) || !mounted) return;

    setState(() => _isPosting = true);
    FocusScope.of(context).unfocus();

    // POST /api/posts/:id/comment { text }. The comment is shown only once
    // the server has saved it.
    var res = await ApiService.addComment(postId, text);
    if (!mounted) return;
    // Not confirmed after all (an older saved login): confirm, then try again.
    if (res['emailNotVerified'] == true && await handleEmailNotVerified(context, res)) {
      if (!mounted) return;
      res = await ApiService.addComment(postId, text);
      if (!mounted) return;
    }
    setState(() => _isPosting = false);

    final saved = res['comment'];
    if (res['success'] == true && saved is Map<String, dynamic>) {
      _commentController.clear();
      setState(() => _comments.insert(0, _commentFrom(saved)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res['message']?.toString() ?? 'Could not post your comment.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1A1A) : theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),
            // Drag Handle
            Container(
              width: 38,
              height: 4.5,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF383E4C) : const Color(0xFFD0D7DE),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 12),

            // Header Title
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    'Comments (${_comments.length})',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Comments List
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null && _comments.isEmpty
                  ? Center(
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
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: _fetchComments,
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  : _comments.isEmpty
                      ? Center(
                          child: Text(
                            'No comments yet. Be the first to comment!',
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                          itemCount: _comments.length,
                          itemBuilder: (context, index) {
                            final comment = _comments[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    radius: 17,
                                    backgroundColor: theme.colorScheme.primary,
                                    child: Text(
                                      comment.userAvatarInitials,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: theme.colorScheme.onPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              comment.userName,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w800,
                                                color:
                                                    theme.colorScheme.onSurface,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              comment.timeAgo,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: theme
                                                    .colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          comment.text,
                                          style: TextStyle(
                                            fontSize: 13,
                                            height: 1.35,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        comment.isLiked = !comment.isLiked;
                                        if (comment.isLiked) {
                                          comment.likes++;
                                        } else {
                                          comment.likes--;
                                        }
                                      });
                                    },
                                    child: Padding(
                                      padding:
                                          const EdgeInsets.only(left: 8, top: 4),
                                      child: Column(
                                        children: [
                                          Icon(
                                            comment.isLiked
                                                ? Icons.favorite_rounded
                                                : Icons.favorite_border_rounded,
                                            size: 16,
                                            color: comment.isLiked
                                                ? const Color(0xFFED4956)
                                                : theme
                                                    .colorScheme.onSurfaceVariant,
                                          ),
                                          if (comment.likes > 0) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              '${comment.likes}',
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w700,
                                                color: theme
                                                    .colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (comment.id != null &&
                                      comment.userId != _myId)
                                    IconButton(
                                      tooltip: 'Report or block',
                                      visualDensity: VisualDensity.compact,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      icon: Icon(
                                        Icons.more_horiz_rounded,
                                        size: 18,
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                      onPressed: () => _commentMenu(comment),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
            ),

            // Comment Input Box
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF222630) : const Color(0xFFF6F8FA),
                border: Border(
                  top: BorderSide(
                    color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: theme.colorScheme.primary,
                    child: Text(
                      'YOU',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _commentController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _addComment(),
                      decoration: InputDecoration(
                        hintText: 'Add a comment...',
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isPosting ? null : _addComment,
                    child: _isPosting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            'Post',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
