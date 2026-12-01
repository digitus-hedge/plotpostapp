import 'package:flutter/material.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../utils/image_urls.dart';
import 'email_verification.dart';
import 'login_prompt.dart';
import 'property_image.dart';
import 'safety_actions.dart';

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
    this.isSeller = false,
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

  /// Written by the person selling this property.
  final bool isSeller;
}

/// Comments on a post: a bottom sheet with the post at the top, the
/// conversation as chat bubbles, and a rounded box to write in.
class CommentsModalSheet extends StatefulWidget {
  const CommentsModalSheet({super.key, required this.post});
  final PropertyPost post;

  @override
  State<CommentsModalSheet> createState() => _CommentsModalSheetState();
}

class _CommentsModalSheetState extends State<CommentsModalSheet> {
  static const int _maxLength = 1000; // the server's limit

  // Ideas for a first comment, when there are none yet.
  static const List<String> _starters = [
    'Is this still available?',
    'What is the final price?',
    'Can I visit this week?',
    'Is the price negotiable?',
  ];

  final TextEditingController _commentController = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final List<CommentItem> _comments = [];
  bool _isLoading = false;
  bool _isPosting = false;
  String? _error;

  /// Your account id (null for guests): your own comments have no Report.
  String? _myId;

  /// Your initials, for the avatar next to the writing box.
  String _myInitials = '';

  /// Comments you just posted slide in.
  final Set<String> _justPosted = {};

  @override
  void initState() {
    super.initState();
    _fetchComments();
    ApiService.currentUserId().then((id) {
      if (mounted) setState(() => _myId = id);
    });
    ApiService.getUser().then((user) {
      final name = user?['name']?.toString() ?? '';
      if (mounted && name.trim().isNotEmpty) {
        setState(() => _myInitials = _initialsOf(name));
      }
    });
    // The send button lights up once there's something to send.
    _commentController.addListener(_onTextChanged);
    // After blocking someone, their comments disappear.
    ApiService.blockListChanged.addListener(_fetchComments);
  }

  void _onTextChanged() => setState(() {});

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
              leading: const Icon(
                Icons.flag_outlined,
                color: Color(0xFFED4956),
              ),
              title: const Text('Report comment'),
              onTap: () => Navigator.pop(sheetContext, 'report'),
            ),
            if (authorId != null)
              ListTile(
                leading: const Icon(
                  Icons.block_rounded,
                  color: Color(0xFFED4956),
                ),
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
    _commentController.removeListener(_onTextChanged);
    _commentController.dispose();
    _inputFocus.dispose();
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

  static String _initialsOf(String name) {
    final parts = name
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    return parts.length > 1
        ? '${parts[0][0]}${parts[1][0]}'.toUpperCase()
        : parts.first[0].toUpperCase();
  }

  /// One comment from GET /api/posts/:id/comments (or the one POST
  /// returns). Missing fields never crash.
  CommentItem _commentFrom(Map<String, dynamic> item) {
    final user = item['user'] is Map<String, dynamic>
        ? item['user'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawName = user['name']?.toString().trim() ?? '';
    final name = rawName.isEmpty ? 'PlotPost user' : rawName;
    final createdAt = item['createdAt']?.toString();
    final isSeller = item['isSeller'] == true;
    return CommentItem(
      id: PropertyPost.idOf(item),
      userId: PropertyPost.idOf(user),
      authorName: name,
      userName: isSeller ? '$name · Seller' : name,
      userAvatarInitials: _initialsOf(name),
      text: item['text']?.toString() ?? '',
      isSeller: isSeller,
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
            (res['comments'] as List).whereType<Map<String, dynamic>>().map(
              _commentFrom,
            ),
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
    if (res['emailNotVerified'] == true &&
        await handleEmailNotVerified(context, res)) {
      if (!mounted) return;
      res = await ApiService.addComment(postId, text);
      if (!mounted) return;
    }
    setState(() => _isPosting = false);

    final saved = res['comment'];
    if (res['success'] == true && saved is Map<String, dynamic>) {
      _commentController.clear();
      final comment = _commentFrom(saved);
      setState(() {
        if (comment.id != null) _justPosted.add(comment.id!);
        _comments.insert(0, comment);
      });
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res['message']?.toString() ?? 'Could not post your comment.',
        ),
      ),
    );
  }

  /// Puts a suggested first comment in the box, ready to edit or send.
  void _useStarter(String text) {
    _commentController.text = text;
    _commentController.selection = TextSelection.collapsed(
      offset: text.length,
    );
    _inputFocus.requestFocus();
  }

  // ------------------------------------------------------------ colours

  // Each person gets their own avatar colour, the same every time.
  static const List<List<Color>> _avatarColors = [
    [Color(0xFFFFB000), Color(0xFFF07818)],
    [Color(0xFF34D399), Color(0xFF059669)],
    [Color(0xFF60A5FA), Color(0xFF2563EB)],
    [Color(0xFFF472B6), Color(0xFFDB2777)],
    [Color(0xFFA78BFA), Color(0xFF7C3AED)],
    [Color(0xFF2DD4BF), Color(0xFF0D9488)],
    [Color(0xFFFB7185), Color(0xFFE11D48)],
  ];

  List<Color> _colorsFor(String key) {
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return _avatarColors[hash % _avatarColors.length];
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final sheetColor = isDark ? const Color(0xFF141414) : Colors.white;

    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: BoxDecoration(
        color: sheetColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            _header(theme, isDark),
            Expanded(child: _body(theme, isDark)),
            _composer(theme, isDark),
          ],
        ),
      ),
    );
  }

  // Drag handle, title with the count, close button, and the post itself.
  Widget _header(ThemeData theme, bool isDark) {
    final colors = theme.colorScheme;
    final post = widget.post;
    final photo = listingPhoto(post);
    final count = _comments.length;
    return Column(
      children: [
        const SizedBox(height: 10),
        Container(
          width: 40,
          height: 4.5,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF3A3A3A) : const Color(0xFFDADDE3),
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 10, 4),
          child: Row(
            children: [
              Text(
                'Comments',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              if (count > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    gradient: plotPostPrimaryGradient,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: plotPostOnAccent,
                    ),
                  ),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Close',
                style: IconButton.styleFrom(
                  backgroundColor: isDark
                      ? const Color(0xFF262626)
                      : const Color(0xFFF2F3F6),
                ),
                icon: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: colors.onSurface,
                ),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        // Which post these comments are on.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF7F7F9),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: SizedBox.square(
                    dimension: 46,
                    child: photo != null && photo.isNotEmpty
                        ? PropertyImage(
                            path: photo,
                            cacheWidth: 140,
                            errorBuilder: (_, _, _) => _photoFallback(isDark),
                          )
                        : _photoFallback(isDark),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.title.isEmpty ? 'Property' : post.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [post.price, post.location]
                            .where((s) => s.trim().isNotEmpty)
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: plotPostTextAccent(context, colors.primary),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Divider(
          height: 1,
          color: colors.outlineVariant.withValues(alpha: 0.5),
        ),
      ],
    );
  }

  Widget _photoFallback(bool isDark) => Container(
    color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE9EAEE),
    child: Icon(
      Icons.home_work_rounded,
      size: 22,
      color: isDark ? Colors.white38 : Colors.black26,
    ),
  );

  Widget _body(ThemeData theme, bool isDark) {
    final colors = theme.colorScheme;
    if (_isLoading && _comments.isEmpty) return _skeleton(isDark);
    if (_error != null && _comments.isEmpty) {
      return _message(
        theme,
        isDark,
        icon: Icons.wifi_off_rounded,
        title: "Comments didn't load",
        body: _error!,
        action: FilledButton.icon(
          onPressed: _fetchComments,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Try again'),
        ),
      );
    }
    if (_comments.isEmpty) {
      return _message(
        theme,
        isDark,
        icon: Icons.forum_rounded,
        title: 'No comments yet',
        body: 'Ask about the price, the location or a visit. The seller '
            'and other buyers see your question.',
        action: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final text in _starters)
              ActionChip(
                label: Text(text),
                labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                ),
                backgroundColor: isDark
                    ? const Color(0xFF1E1E1E)
                    : const Color(0xFFF7F7F9),
                side: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.6),
                ),
                shape: const StadiumBorder(),
                onPressed: () => _useStarter(text),
              ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _fetchComments,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        itemCount: _comments.length,
        itemBuilder: (context, index) {
          final comment = _comments[index];
          final row = _commentRow(theme, isDark, comment);
          if (comment.id == null || !_justPosted.contains(comment.id)) {
            return row;
          }
          // Your new comment slides in.
          return TweenAnimationBuilder<double>(
            key: ValueKey('new-${comment.id}'),
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            builder: (context, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 16 * (1 - t)),
                child: child,
              ),
            ),
            child: row,
          );
        },
      ),
    );
  }

  Widget _commentRow(ThemeData theme, bool isDark, CommentItem comment) {
    final colors = theme.colorScheme;
    final mine = _myId != null && comment.userId == _myId;
    final avatar = _colorsFor(comment.userId ?? comment.authorName);
    final bubble = mine
        ? (isDark ? const Color(0xFF2A2116) : const Color(0xFFFFF4E5))
        : (isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF4F5F8));
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _avatar(comment.userAvatarInitials, avatar, radius: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 11),
                  decoration: BoxDecoration(
                    color: bubble,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(4),
                      topRight: Radius.circular(18),
                      bottomLeft: Radius.circular(18),
                      bottomRight: Radius.circular(18),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 2,
                        children: [
                          Text(
                            comment.authorName,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: colors.onSurface,
                            ),
                          ),
                          if (comment.isSeller) _tag('Seller', accent: true),
                          if (mine) _tag('You'),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        comment.text,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 4),
                  child: Text(
                    comment.timeAgo,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (comment.id != null && !mine)
            IconButton(
              tooltip: 'Report or block',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.more_vert_rounded,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
              onPressed: () => _commentMenu(comment),
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _tag(String label, {bool accent = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      gradient: accent ? plotPostPrimaryGradient : null,
      color: accent
          ? null
          : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        color: accent
            ? plotPostOnAccent
            : Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _avatar(String initials, List<Color> colors, {double radius = 18}) =>
      Container(
        width: radius * 2,
        height: radius * 2,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: Text(
          initials,
          style: TextStyle(
            fontSize: radius * 0.66,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: 0.3,
          ),
        ),
      );

  // Grey placeholder rows while the comments load.
  Widget _skeleton(bool isDark) {
    final shade = isDark ? const Color(0xFF222222) : const Color(0xFFF0F1F4);
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: shade,
        borderRadius: BorderRadius.circular(8),
      ),
    );
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      itemCount: 4,
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: shade, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(90, 11),
                const SizedBox(height: 8),
                bar(i.isEven ? 220 : 160, 34),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(
    ThemeData theme,
    bool isDark, {
    required IconData icon,
    required String title,
    required String body,
    required Widget action,
  }) {
    final colors = theme.colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? const Color(0xFF2A2116) : const Color(0xFFFFF4E5),
            ),
            child: Icon(
              icon,
              size: 30,
              color: plotPostTextAccent(context, colors.primary),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          action,
        ],
      ),
    );
  }

  // Your avatar, a rounded box to write in, and a round send button.
  Widget _composer(ThemeData theme, bool isDark) {
    final colors = theme.colorScheme;
    final text = _commentController.text.trim();
    final canSend = text.isNotEmpty && !_isPosting;
    final length = _commentController.text.length;
    final nearLimit = length > _maxLength - 100;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141414) : Colors.white,
        border: Border(
          top: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _myInitials.isEmpty
                    ? CircleAvatar(
                        radius: 17,
                        backgroundColor: isDark
                            ? const Color(0xFF262626)
                            : const Color(0xFFF2F3F6),
                        child: Icon(
                          Icons.person_rounded,
                          size: 20,
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    : _avatar(
                        _myInitials,
                        _colorsFor(_myId ?? _myInitials),
                        radius: 17,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _commentController,
                  focusNode: _inputFocus,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: _maxLength,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.newline,
                  style: TextStyle(fontSize: 14.5, color: colors.onSurface),
                  decoration: InputDecoration(
                    hintText: 'Add a comment…',
                    hintStyle: TextStyle(
                      fontSize: 14,
                      color: colors.onSurfaceVariant,
                    ),
                    counterText: '',
                    filled: true,
                    fillColor: isDark
                        ? const Color(0xFF1E1E1E)
                        : const Color(0xFFF4F5F8),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(
                        color: const Color(0xFFF07818).withValues(alpha: 0.7),
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: _sendButton(canSend, isDark),
              ),
            ],
          ),
          if (nearLimit)
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 4, right: 56),
                child: Text(
                  '$length / $_maxLength',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: length >= _maxLength
                        ? const Color(0xFFDC2626)
                        : colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sendButton(bool canSend, bool isDark) {
    return Semantics(
      button: true,
      enabled: canSend,
      label: 'Post comment',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: canSend || _isPosting ? plotPostPrimaryGradient : null,
          color: canSend || _isPosting
              ? null
              : (isDark ? const Color(0xFF262626) : const Color(0xFFE9EAEE)),
          boxShadow: canSend
              ? [
                  BoxShadow(
                    color: const Color(0xFFF07818).withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: canSend ? _addComment : null,
            child: Center(
              child: _isPosting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: plotPostOnAccent,
                      ),
                    )
                  : Icon(
                      Icons.arrow_upward_rounded,
                      size: 22,
                      color: canSend
                          ? plotPostOnAccent
                          : (isDark ? Colors.white38 : Colors.black38),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
