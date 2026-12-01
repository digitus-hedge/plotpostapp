import 'package:flutter/material.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import '../services/saved_posts_store.dart';
import '../theme/app_colors.dart';
import '../widgets/email_verification.dart';
import '../widgets/login_prompt.dart';
import '../widgets/explore_tile.dart';
import '../widgets/loading_placeholders.dart' show exploreTileAspectRatio;
import '../widgets/safety_actions.dart';
import 'chat_screen.dart';
import 'property_details_screen.dart';

/// Opens a seller's public profile from anywhere (post cards, the details
/// page, the Following row, follow notifications).
Future<void> openSellerProfile(
  BuildContext context, {
  required String userId,
  String name = '',
}) {
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => SellerProfileScreen(userId: userId, initialName: name),
    ),
  );
}

/// A seller's public page: who they are, their numbers, and their listings
/// in two tabs (Live, Sold / Rented). Never shows their email or phone.
class SellerProfileScreen extends StatefulWidget {
  const SellerProfileScreen({
    super.key,
    required this.userId,
    this.initialName = '',
  });

  final String userId;

  /// Shown in the title while the profile loads.
  final String initialName;

  @override
  State<SellerProfileScreen> createState() => _SellerProfileScreenState();
}

class _SellerProfileScreenState extends State<SellerProfileScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final SavedPostsStore _saved = SavedPostsStore.instance;

  Map<String, dynamic>? _user;
  String? _error;
  bool _loading = true;
  bool _followBusy = false;

  // One list per tab: 0 = Live, 1 = Sold / Rented.
  final List<_ListingsTab> _lists = [_ListingsTab(), _ListingsTab()];

  @override
  void initState() {
    super.initState();
    _saved.keys.addListener(_onSavedChanged);
    _load();
  }

  @override
  void dispose() {
    _saved.keys.removeListener(_onSavedChanged);
    _tabs.dispose();
    super.dispose();
  }

  void _onSavedChanged() {
    if (mounted) setState(() {});
  }

  // ---------- data ----------

  String _text(String key) => _user?[key]?.toString().trim() ?? '';

  int _stat(String key) {
    final stats = _user?['stats'];
    final value = stats is Map ? stats[key] : null;
    return value is num ? value.toInt() : 0;
  }

  bool get _isYou => _user?['isYou'] == true;
  bool get _isFollowing => _user?['isFollowing'] == true;
  bool get _blockedByMe => _user?['blockedByMe'] == true;
  String get _name {
    final name = _text('name');
    if (name.isNotEmpty) return name;
    return widget.initialName.trim().isEmpty
        ? 'Seller'
        : widget.initialName.trim();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _user == null;
      _error = null;
    });
    try {
      final user = await ApiService.getPublicProfile(widget.userId);
      if (!mounted) return;
      setState(() {
        _user = user;
        _loading = false;
      });
      await Future.wait([
        _loadListings(0, fresh: true),
        _loadListings(1, fresh: true),
      ]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _loadListings(int tab, {bool fresh = false}) async {
    final list = _lists[tab];
    if (list.loading) return;
    if (!fresh && !list.hasMore) return;
    final request = ++list.request;
    setState(() {
      list.loading = true;
      list.error = null;
    });
    try {
      final page = await ApiService.getUserPosts(
        widget.userId,
        sold: tab == 1,
        page: fresh ? 1 : list.page + 1,
      );
      if (!mounted || request != list.request) return;
      setState(() {
        list.posts = fresh ? page.posts : [...list.posts, ...page.posts];
        list.page = page.page;
        list.hasMore = page.hasMore;
        list.total = page.total;
        list.loading = false;
        list.loaded = true;
      });
    } catch (e) {
      if (!mounted || request != list.request) return;
      setState(() {
        list.loading = false;
        list.error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // ---------- actions ----------

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggleFollow() async {
    if (_followBusy || _user == null) return;
    final loggedIn = await ensureLoggedIn(
      context,
      title: 'Log in to follow sellers',
      message: 'Their new posts show in your Following tab.',
    );
    if (!loggedIn || !mounted) return;
    final follow = !_isFollowing;
    setState(() => _followBusy = true);
    final ok = await ApiService.toggleFollow(widget.userId, follow);
    if (!mounted) return;
    setState(() => _followBusy = false);
    if (!ok) {
      _message('Could not update. Please try again.');
      return;
    }
    await _refreshProfile();
    _message(follow ? 'Following $_name' : 'Unfollowed $_name');
  }

  /// Reloads only the header (follow state and numbers).
  Future<void> _refreshProfile() async {
    try {
      final user = await ApiService.getPublicProfile(widget.userId);
      if (mounted) setState(() => _user = user);
    } catch (_) {
      // Keep what's shown.
    }
  }

  Future<void> _openChat() async {
    final loggedIn = await ensureLoggedIn(
      context,
      title: 'Log in to message sellers',
      message: 'Chats are saved on your PlotPost account.',
    );
    if (!loggedIn || !mounted) return;
    if (!await ensureEmailVerified(context) || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          recipientUserId: widget.userId,
          userName: _name,
          userInitials: _initialsOf(_name),
        ),
      ),
    );
  }

  Future<void> _onMenu(String action) async {
    if (action == 'report') {
      await reportPerson(context, userId: widget.userId, name: _name);
    } else if (action == 'block') {
      final blocked = await blockPerson(
        context,
        userId: widget.userId,
        name: _name,
      );
      if (blocked) await _load();
    } else if (action == 'unblock') {
      final unblocked = await unblockPerson(
        context,
        userId: widget.userId,
        name: _name,
      );
      if (unblocked) await _load();
    }
  }

  Future<void> _openPost(PropertyPost post) async {
    await openPostDetails(context, post, fallbackLocation: 'Kozhikode');
  }

  Future<void> _toggleSaved(PropertyPost post) async {
    final error = await _saved.toggle(post);
    if (error != null) _message(error);
  }

  static String _initialsOf(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'P';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  static String _memberSince(String? iso) {
    final date = iso == null ? null : DateTime.tryParse(iso);
    if (date == null) return '';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = date.toLocal();
    return 'Member since ${months[local.month - 1]} ${local.year}';
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        title: Text(
          _name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
          ),
        ),
        actions: [
          if (_user != null && !_isYou)
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert_rounded),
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
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? Center(
              child: CircularProgressIndicator(
                color: theme.colorScheme.primary,
              ),
            )
          : _user == null
          ? _errorView(theme)
          : NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverToBoxAdapter(child: _header(theme)),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _TabBarDelegate(
                    TabBar(
                      controller: _tabs,
                      indicatorColor: theme.colorScheme.primary,
                      indicatorWeight: 2,
                      labelColor: theme.colorScheme.onSurface,
                      unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                      labelStyle: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                      tabs: [
                        Tab(text: 'Live (${_stat('listings')})'),
                        Tab(text: 'Sold / Rented (${_stat('soldOrRented')})'),
                      ],
                    ),
                    theme.scaffoldBackgroundColor,
                  ),
                ),
              ],
              body: TabBarView(
                controller: _tabs,
                children: [_listingsView(0, theme), _listingsView(1, theme)],
              ),
            ),
    );
  }

  Widget _errorView(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.person_off_outlined,
              size: 44,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              _error ?? 'This account isn\'t available.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }

  Widget _header(ThemeData theme) {
    final photo = _text('profileImage');
    final role = _text('profession');
    final agency = _text('agency');
    final location = _text('location');
    final bio = _text('bio');
    final since = _memberSince(_user?['memberSince']?.toString());
    final subtitle = [role, agency].where((t) => t.isNotEmpty).join(' · ');

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: theme.colorScheme.primary,
                backgroundImage: photo.startsWith('http')
                    ? NetworkImage(photo)
                    : null,
                child: photo.startsWith('http')
                    ? null
                    : Text(
                        _initialsOf(_name),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onPrimary,
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: plotPostTextAccent(
                            context,
                            theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (since.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        since,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (bio.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              bio,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _metric(
                  theme,
                  _stat('listings'),
                  'Live listings',
                  Icons.home_work_outlined,
                ),
              ),
              Expanded(
                child: _metric(
                  theme,
                  _stat('soldOrRented'),
                  'Sold / rented',
                  Icons.task_alt_rounded,
                ),
              ),
              Expanded(
                child: _metric(
                  theme,
                  _stat('followers'),
                  'Followers',
                  Icons.people_outline_rounded,
                ),
              ),
            ],
          ),
          if (!_isYou) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: _isFollowing
                        ? OutlinedButton(
                            onPressed: _followBusy ? null : _toggleFollow,
                            child: const Text(
                              'Following',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          )
                        : FilledButton(
                            onPressed: _followBusy || _blockedByMe
                                ? null
                                : _toggleFollow,
                            child: const Text(
                              'Follow',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: _blockedByMe ? null : _openChat,
                      icon: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 18,
                      ),
                      label: const Text(
                        'Message',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _metric(ThemeData theme, int value, String label, IconData icon) {
    return SizedBox(
      height: 64,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(height: 4),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _listingsView(int tab, ThemeData theme) {
    final list = _lists[tab];
    Widget message(IconData icon, String text, {Widget? action}) => ListView(
      // Scrollable so pull-to-refresh still works.
      children: [
        const SizedBox(height: 60),
        Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (action != null) ...[
          const SizedBox(height: 12),
          Center(child: action),
        ],
      ],
    );

    Widget content;
    if (_blockedByMe) {
      content = message(
        Icons.block_rounded,
        "You blocked $_name, so their listings are hidden.",
        action: OutlinedButton(
          onPressed: () => _onMenu('unblock'),
          child: const Text('Unblock'),
        ),
      );
    } else if (!list.loaded && list.loading) {
      content = Center(
        child: CircularProgressIndicator(color: theme.colorScheme.primary),
      );
    } else if (list.error != null && list.posts.isEmpty) {
      content = message(
        Icons.wifi_off_rounded,
        list.error!,
        action: OutlinedButton(
          onPressed: () => _loadListings(tab, fresh: true),
          child: const Text('Try again'),
        ),
      );
    } else if (list.posts.isEmpty) {
      content = message(
        tab == 0 ? Icons.home_work_outlined : Icons.task_alt_rounded,
        tab == 0
            ? 'No live listings right now.'
            : 'No sold or rented listings yet.',
      );
    } else {
      content = NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.pixels >
              notification.metrics.maxScrollExtent - 400) {
            _loadListings(tab);
          }
          return false;
        },
        // Two columns: photo, price and area, like Explore.
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 12,
                  childAspectRatio: exploreTileAspectRatio,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final post = list.posts[index];
                  // Sold / Rented show as a label on the photo.
                  return ExploreTile(
                    key: ValueKey('seller-$tab-${post.storageKey}'),
                    post: post,
                    isSaved: _saved.isSaved(post),
                    onToggleSaved: () => _toggleSaved(post),
                    onTap: () => _openPost(post),
                  );
                }, childCount: list.posts.length),
              ),
            ),
            if (list.hasMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 12)),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: theme.colorScheme.primary,
      onRefresh: () async {
        await _refreshProfile();
        await _loadListings(tab, fresh: true);
      },
      child: content,
    );
  }
}

/// One tab's list and paging state.
class _ListingsTab {
  List<PropertyPost> posts = [];
  int page = 0;
  int total = 0;
  bool hasMore = true;
  bool loading = false;
  bool loaded = false;
  String? error;
  int request = 0;
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  _TabBarDelegate(this.tabBar, this.background);

  final TabBar tabBar;
  final Color background;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(color: background, child: tabBar);
  }

  @override
  bool shouldRebuild(_TabBarDelegate oldDelegate) =>
      oldDelegate.tabBar != tabBar || oldDelegate.background != background;
}
