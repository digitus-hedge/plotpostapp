import 'package:flutter/material.dart';

import '../widgets/empty_state.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import '../theme/app_colors.dart';
import '../theme/property_icon_helper.dart';
import '../widgets/property_image.dart';
import 'create_post_screen.dart';
import 'edit_post_screen.dart';
import 'property_details_screen.dart';

class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({
    super.key,
    required this.userPosts,
    required this.onPublishPost,
    required this.onDeletePost,
  });

  final List<PropertyPost> userPosts;
  final PostPublisher onPublishPost;
  final ValueChanged<PropertyPost> onDeletePost;

  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  String _activeFilter = 'All';

  /// Starts with what the screen was given and is replaced by the latest
  /// list from the server (status, expiry and removed labels).
  late List<PropertyPost> _posts = List.of(widget.userPosts);

  /// Listings with a status change or renew in progress.
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final mine = await ApiService.getMyPosts();
    if (!mounted) return;
    // Keep posts that aren't on the server yet (no id) at the top.
    final local = widget.userPosts.where((post) => post.id == null);
    if (mine.isEmpty && _posts.any((post) => post.id != null)) return;
    setState(() => _posts = [...local, ...mine]);
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Mark sold / rented / active, or renew.
  Future<void> _change(PropertyPost post, String action) async {
    final id = post.id;
    if (id == null || _busy.contains(id)) return;
    setState(() => _busy.add(id));
    final result = action == 'renew'
        ? await ApiService.renewPost(id)
        : await ApiService.setPostStatus(id, action);
    if (!mounted) return;
    setState(() => _busy.remove(id));
    _snack(
      result['message']?.toString() ??
          (result['success'] == true
              ? 'Saved.'
              : 'Could not update. Please try again.'),
    );
    if (result['success'] == true) await _reload();
  }

  Future<void> _delete(PropertyPost post) async {
    final id = post.id;
    if (id != null && !await ApiService.deletePost(id)) {
      _snack('Could not delete the listing. Please try again.');
      return;
    }
    if (!mounted) return;
    setState(() => _posts.removeWhere((p) => p.storageKey == post.storageKey));
    widget.onDeletePost(post);
    _snack('Property listing removed.');
  }

  /// The label above each listing: what buyers see and how long it shows.
  (String, Color) _statusLabel(PropertyPost post, ThemeData theme) {
    const sold = Color(0xFFD32F2F);
    const rented = Color(0xFFE67E22);
    if (post.isRemoved) return ('Removed by PlotPost', theme.colorScheme.error);
    if (post.isSold) return ('Sold', sold);
    if (post.isRented) return ('Rented', rented);
    if (post.isExpired) return ('Expired', theme.colorScheme.onSurfaceVariant);
    final days = post.daysLeft;
    if (days == null)
      return ('Live', plotPostTextAccent(context, theme.colorScheme.primary));
    if (days <= 3) {
      return (
        days == 0
            ? 'Expires today'
            : 'Expires in $days ${days == 1 ? 'day' : 'days'}',
        rented,
      );
    }
    return (
      'Live · $days days left',
      plotPostTextAccent(context, theme.colorScheme.primary),
    );
  }

  bool _canRenew(PropertyPost post) =>
      !post.isRemoved &&
      !post.isSold &&
      !post.isRented &&
      (post.isExpired || (post.daysLeft ?? 99) <= 7);

  void _openCreatePost() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreatePostScreen(onPublish: widget.onPublishPost),
      ),
    );
  }

  /// The New Post form, filled in. It saves to the server itself; when it
  /// closes with the saved post, the list is fetched again.
  Future<void> _openEdit(PropertyPost post) async {
    final saved = await Navigator.of(context).push<PropertyPost>(
      MaterialPageRoute(
        builder: (_) =>
            EditPostScreen(post: post, onPublish: widget.onPublishPost),
      ),
    );
    if (saved == null || !mounted) return;
    _snack('Changes saved.');
    await _reload();
  }

  void _openDetails(PropertyPost post) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PropertyDetailsScreen(
          post: post,
          isSaved: false,
          fallbackLocation: 'Kozhikode',
          onToggleSaved: () {},
          onShowInterest: () {},
        ),
      ),
    );
  }

  void _confirmDelete(PropertyPost post) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Listing'),
        content: Text('Are you sure you want to remove "${post.title}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFED4956),
            ),
            onPressed: () {
              Navigator.pop(dialogContext);
              _delete(post);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final filters = [
      'All',
      'Live',
      'Expired',
      'Sold / rented',
      'For sale',
      'For rent',
    ];

    final filtered = _posts.where((post) {
      switch (_activeFilter) {
        case 'All':
          return true;
        case 'Live':
          return post.isLive;
        case 'Expired':
          return post.isExpired && !post.isRemoved;
        case 'Sold / rented':
          return post.isSold || post.isRented;
        default:
          return post.deal == _activeFilter;
      }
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
          'My Listed Properties',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Add Property',
            icon: Icon(
              Icons.add_circle_outline_rounded,
              size: 24,
              color: theme.colorScheme.primary,
            ),
            onPressed: _openCreatePost,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Subheader Banner & Filter Chips
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_posts.length} ${_posts.length == 1 ? 'property' : 'properties'} · ${_posts.where((p) => p.isLive).length} live in the feed',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: filters.map((filter) {
                      final isSelected = _activeFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(filter),
                          selected: isSelected,
                          selectedColor: theme.colorScheme.primary.withValues(
                            alpha: 0.18,
                          ),
                          backgroundColor: isDark
                              ? const Color(0xFF242424)
                              : const Color(0xFFF1F5F9),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: isSelected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                          side: BorderSide(
                            color: isSelected
                                ? theme.colorScheme.primary.withValues(
                                    alpha: 0.4,
                                  )
                                : (isDark
                                      ? const Color(0xFF2E2E2E)
                                      : const Color(0xFFE2E8F0)),
                            width: 0.8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          onSelected: (_) =>
                              setState(() => _activeFilter = filter),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          // Property Listings Feed
          Expanded(
            child: filtered.isEmpty
                ? ListView(
                    padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
                    children: [
                      _posts.isEmpty
                          ? EmptyState(
                              icon: Icons.add_home_work_outlined,
                              title: 'No listings yet',
                              message: 'Post your first property and buyers in your area will see it on Home.',
                              actionLabel: 'Post your first property',
                              onAction: _openCreatePost,
                            )
                          : const EmptyState(
                              icon: Icons.filter_list_off_rounded,
                              title: 'Nothing here',
                              message: 'None of your listings are in this group right now.',
                            ),
                    ],
                  )
                : RefreshIndicator(
                    color: theme.colorScheme.primary,
                    onRefresh: _reload,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final post = filtered[index];
                        return KeyedSubtree(
                          key: ValueKey(post.storageKey),
                          child: _buildListingCard(post, theme),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildListingCard(PropertyPost post, ThemeData theme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Image / Video Thumbnail
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 88,
                    height: 88,
                    color: post.color,
                    child: post.imagePaths.isNotEmpty
                        ? PropertyImage(
                            path: post.imagePaths.first,
                            fit: BoxFit.cover,
                            cacheWidth: 300,
                            errorBuilder: (_, _, _) => Container(
                              color: post.color,
                              child: Icon(
                                PropertyIconHelper.getPropertyTypeIcon(
                                  post.type,
                                ),
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          )
                        : Center(
                            child: Icon(
                              post.video
                                  ? Icons.play_circle_fill_rounded
                                  : PropertyIconHelper.getPropertyTypeIcon(
                                      post.type,
                                    ),
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),

                // Details Column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Builder(
                            builder: (context) {
                              final (label, color) = _statusLabel(post, theme);
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: color,
                                  ),
                                ),
                              );
                            },
                          ),
                          const Spacer(),
                          Text(
                            post.age,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      // Why PlotPost removed it (only the seller sees this).
                      if (post.isRemoved && post.removedReason.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Reason: ${post.removedReason}. Buyers can no longer see this listing. Questions? Help Center → Contact Support.',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.error,
                          ),
                        ),
                      ],
                      if (!post.isRemoved &&
                          (post.isExpired || post.isSold || post.isRented)) ...[
                        const SizedBox(height: 4),
                        Text(
                          post.isExpired
                              ? 'Not shown in the feed. Renew it to show it for another 90 days.'
                              : 'Not shown in the feed. Mark it as active if it\'s available again.',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        post.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSurface,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        post.price.isNotEmpty ? post.price : 'Price on request',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: plotPostTextAccent(
                            context,
                            theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          Divider(
            height: 1,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),

          // Actions Row (View, Edit, Delete)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: () => _openDetails(post),
                  icon: const Icon(Icons.visibility_outlined, size: 16),
                  label: const Text('View'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openEdit(post),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_canRenew(post))
                  TextButton.icon(
                    onPressed: _busy.contains(post.id)
                        ? null
                        : () => _change(post, 'renew'),
                    icon: const Icon(Icons.autorenew_rounded, size: 16),
                    label: const Text('Renew'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const Spacer(),
                if (post.id != null && !post.isRemoved)
                  _busy.contains(post.id)
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : PopupMenuButton<String>(
                          tooltip: 'Mark as sold, rented or active',
                          icon: const Icon(Icons.more_vert_rounded, size: 20),
                          onSelected: (action) => _change(post, action),
                          itemBuilder: (_) => [
                            if (!post.isSold)
                              const PopupMenuItem(
                                value: 'sold',
                                child: ListTile(
                                  leading: Icon(Icons.sell_outlined),
                                  title: Text('Mark as sold'),
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            if (!post.isRented)
                              const PopupMenuItem(
                                value: 'rented',
                                child: ListTile(
                                  leading: Icon(Icons.key_outlined),
                                  title: Text('Mark as rented'),
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            if (post.isSold || post.isRented || post.isExpired)
                              const PopupMenuItem(
                                value: 'active',
                                child: ListTile(
                                  leading: Icon(
                                    Icons.check_circle_outline_rounded,
                                  ),
                                  title: Text('Mark as active'),
                                  subtitle: Text(
                                    'Shows in the feed for 90 days',
                                  ),
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            if (post.isLive)
                              const PopupMenuItem(
                                value: 'renew',
                                child: ListTile(
                                  leading: Icon(Icons.autorenew_rounded),
                                  title: Text('Renew'),
                                  subtitle: Text(
                                    'Show it for 90 days from today',
                                  ),
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                          ],
                        ),
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: Color(0xFFED4956),
                  ),
                  onPressed: () => _confirmDelete(post),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
