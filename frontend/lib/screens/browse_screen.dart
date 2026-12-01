import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/kerala_locations.dart';
import '../services/current_area.dart';
import '../models/property_post.dart';
import '../services/api_service.dart';
import '../services/push_service.dart';
import '../services/saved_posts_store.dart';
import '../theme/app_colors.dart';
import '../utils/listing_format.dart';
import '../widgets/empty_state.dart';
import '../widgets/explore_tile.dart';
import '../widgets/login_prompt.dart';
import '../widgets/loading_placeholders.dart';
import '../widgets/property_post_card.dart';
import '../widgets/terms_gate.dart';
import 'saved_screen.dart';
import 'create_post_screen.dart';
import 'filter_screen.dart';
import 'notifications_screen.dart';
import 'messages_screen.dart';
import 'profile_screen.dart';
import 'property_details_screen.dart';
import 'seller_profile_screen.dart';
import 'show_interest_screen.dart';

/// The Filter screen's choices, as Browse keeps them.
typedef _FilterChoice = ({
  String platform,
  String deal,
  Set<String> types,
  String locality,
  RangeValues priceRange,
  bool videoOnly,
  int minBedrooms,
  double? minArea,
  double? maxArea,
  String areaUnit,
});

class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key, this.isGuest = false});
  final bool isGuest;

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  String activePlatform = 'All';
  int selectedNav = 0;
  String _topFeedMode = 'Nearby';
  // Names of suggested sellers you follow (for the + / ✓ buttons).
  final Set<String> _followedSellers = {};

  // Following tab: loaded from the server (feed=following) when first opened.
  final List<PropertyPost> _followingPosts = [];
  bool _followingLoading = false;
  bool _followingLoaded = false;
  bool? _followingLoggedIn;
  String? _followingError;

  /// Empty = all of Kozhikode (no locality filter).
  String locality = '';
  String searchQuery = '';
  Set<String> selectedTypes = {};
  final List<PropertyPost> _userPosts = [];
  String selectedDeal = 'Any';
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _suggestedSellers = [];
  bool _loadingSellers = false;

  // Filter screen values (price slider in lakhs; ends = no limit).
  static const RangeValues _anyPrice = FilterScreen.anyPrice;
  RangeValues _priceRange = _anyPrice;
  bool _videoOnly = false;
  int _minBedrooms = 0;
  // Size limits as typed on the Filter screen, in [_areaUnit] ('cents' or
  // 'sq ft'). Null = no limit.
  double? _minArea, _maxArea;
  String _areaUnit = 'cents';

  // Home feed, loaded from the server a page at a time.
  final List<PropertyPost> _feedPosts = [];
  int _feedPage = 0;
  int _feedTotal = 0;
  bool _feedHasMore = true;
  bool _feedLoading = false;
  bool _feedLoadingMore = false;
  String? _feedError;
  int _feedRequest = 0; // newer requests win over slower older ones
  Timer? _searchDebounce;

  // The bell's number: unread notifications (only when logged in).
  int _unread = 0;

  // Explore shows a two-column grid, or the full cards.
  bool _exploreGrid = true;

  // Saved tab.
  final SavedPostsStore _saved = SavedPostsStore.instance;
  List<PropertyPost> _savedPosts = [];
  bool _savedLoading = false;
  String? _savedError;

  @override
  void initState() {
    super.initState();
    _saved.keys.addListener(_onSavedChanged);
    // Blocking someone hides their posts: reload what's shown.
    ApiService.blockListChanged.addListener(_onBlockListChanged);
    // Logging in from a prompt: reload, so phone numbers hidden from guests show.
    ApiService.loggedInChanged.addListener(_onBlockListChanged);
    // Logged in: phone saves move to the account here (once).
    _saved.load();
    _reloadFeed();
    _loadSuggestedSellers();
    _loadUnread();
    // Phone alerts for this account (asks for permission once).
    PushService.instance.start();
    // Google sign-ups and older accounts agree to the Terms of Use first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ensureTermsAccepted(context);
    });
  }

  void _onSavedChanged() {
    if (mounted) setState(() {});
  }

  void _onBlockListChanged() {
    if (!mounted) return;
    _reloadFeed(clear: false);
    _loadSuggestedSellers();
    _loadUnread();
    if (_followingLoaded) _loadFollowing();
    if (selectedNav == 3) _loadSavedTab();
  }

  void _switchFeed(String mode) {
    if (_topFeedMode == mode) return;
    final firstTime = mode == 'Following' && !_followingLoaded;
    setState(() {
      _topFeedMode = mode;
      // Placeholders straight away, not a flash of "nothing yet".
      if (firstTime) _followingLoading = true;
    });
    if (firstTime) _loadFollowing();
  }

  /// Posts from sellers you follow, plus your own (GET /posts?feed=following).
  Future<void> _loadFollowing() async {
    if (!await ApiService.isLoggedIn()) {
      if (mounted) {
        setState(() {
          _followingLoggedIn = false;
          _followingPosts.clear();
          _followingLoaded = true;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _followingLoggedIn = true;
        _followingLoading = true;
        _followingError = null;
      });
    }
    try {
      final page = await ApiService.getPosts(
        limit: 30,
        filters: const FeedFilters(feed: 'following'),
      );
      if (!mounted) return;
      setState(() {
        _followingPosts
          ..clear()
          ..addAll(page.posts);
        _followingLoaded = true;
        _followingLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _followingError = error.toString().replaceFirst('Exception: ', '');
        _followingLoading = false;
        _followingLoaded = true;
      });
    }
  }

  Future<void> _loadUnread() async {
    if (!await ApiService.isLoggedIn()) {
      if (mounted && _unread != 0) setState(() => _unread = 0);
      return;
    }
    try {
      final res = await ApiService.getNotifications();
      final unread = res['unread'];
      if (mounted && unread is num) setState(() => _unread = unread.toInt());
    } catch (_) {
      // Keep the last number.
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
    _loadUnread();
  }

  bool _isSaved(PropertyPost post) => _saved.isSaved(post);

  Future<void> _loadSuggestedSellers() async {
    setState(() => _loadingSellers = true);
    try {
      final sellers = await ApiService.getSuggestedSellers();
      if (!mounted) return;
      setState(() {
        _suggestedSellers = sellers;
        for (final s in sellers) {
          if (s['isFollowing'] == true) {
            _followedSellers.add(s['name']?.toString() ?? '');
          }
        }
        _loadingSellers = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingSellers = false);
    }
  }

  Future<void> _toggleFollowUser(Map<String, dynamic> seller) async {
    final name = seller['name']?.toString() ?? '';
    final id = seller['_id']?.toString() ?? seller['id']?.toString();
    final isFollowing = _followedSellers.contains(name);

    setState(() {
      if (isFollowing) {
        _followedSellers.remove(name);
      } else {
        _followedSellers.add(name);
      }
    });

    if (id != null) {
      try {
        await ApiService.toggleFollow(id, !isFollowing);
      } catch (_) {}
      if (_followingLoaded) _loadFollowing();
    }
  }

  /// What the feed asks the server for right now.
  FeedFilters get _filters => _feedFiltersFor((
    platform: activePlatform,
    deal: selectedDeal,
    types: selectedTypes,
    locality: locality,
    priceRange: _priceRange,
    videoOnly: _videoOnly,
    minBedrooms: _minBedrooms,
    minArea: _minArea,
    maxArea: _maxArea,
    areaUnit: _areaUnit,
  ));

  /// The server query for a set of filter choices, plus the search words.
  FeedFilters _feedFiltersFor(_FilterChoice choice) {
    // The slider is in lakhs; rentals are priced per month, so the slider
    // only applies to sale prices.
    final usePrice = choice.deal != 'For rent';
    final price = choice.priceRange;
    final minArea = choice.minArea, maxArea = choice.maxArea;
    return FeedFilters(
      platform: choice.platform,
      locality: choice.locality,
      query: searchQuery,
      types: choice.types,
      deal: choice.deal,
      minPrice: usePrice && price.start > _anyPrice.start
          ? (price.start * 100000).round()
          : null,
      maxPrice: usePrice && price.end < _anyPrice.end
          ? (price.end * 100000).round()
          : null,
      videoOnly: choice.videoOnly,
      minBedrooms: choice.minBedrooms,
      minArea: minArea == null ? null : toSquareFeet(minArea, choice.areaUnit),
      maxArea: maxArea == null
          ? null
          : toSquareFeet(maxArea, choice.areaUnit, roundUp: true),
    );
  }

  /// The Filter screen's values as Browse keeps them.
  _FilterChoice _choiceFrom(Map<String, dynamic> result) {
    // "All Ernakulam" means the whole district: search for "Ernakulam".
    final newLocality = result['locality'] as String? ?? allOf(defaultDistrict);
    final district = result['district'] as String? ?? defaultDistrict;
    return (
      platform: result['platform'] as String? ?? 'All',
      deal: result['deal'] as String? ?? 'Any',
      types: Set<String>.from(
        result['types'] as Set<String>? ?? const <String>{},
      ),
      locality: newLocality == allOf(defaultDistrict)
          ? ''
          : newLocality == allOf(district)
          ? district
          : newLocality,
      priceRange: result['priceRange'] as RangeValues? ?? _anyPrice,
      videoOnly: result['videoOnly'] == true,
      minBedrooms: result['minBedrooms'] as int? ?? 0,
      minArea: result['minArea'] as double?,
      maxArea: result['maxArea'] as double?,
      areaUnit: result['areaUnit'] as String? ?? 'cents',
    );
  }

  /// How many properties the Filter screen's values would show (its
  /// button count). Null if the server can't be reached.
  Future<int?> _countMatches(Map<String, dynamic> result) async {
    try {
      final page = await ApiService.getPosts(
        limit: 1,
        filters: _feedFiltersFor(_choiceFrom(result)),
      );
      return page.total;
    } catch (_) {
      return null;
    }
  }

  /// Page 1 with the current filters. After a filter change the old results
  /// are cleared (a spinner shows); pull to refresh keeps them ([clear]
  /// false). Returns false if it failed.
  Future<bool> _reloadFeed({bool clear = true}) async {
    final request = ++_feedRequest;
    setState(() {
      if (clear) _feedPosts.clear();
      _feedLoading = true;
      _feedLoadingMore = false;
      _feedError = null;
    });
    try {
      final page = await ApiService.getPosts(page: 1, filters: _filters);
      if (!mounted || request != _feedRequest) return false;
      setState(() {
        _feedPosts
          ..clear()
          ..addAll(page.posts);
        _feedPage = 1;
        _feedTotal = page.total;
        _feedHasMore = page.hasMore;
        _feedLoading = false;
      });
      return true;
    } catch (error) {
      if (!mounted || request != _feedRequest) return false;
      setState(() {
        _feedLoading = false;
        _feedError = error.toString().replaceFirst('Exception: ', '');
      });
      return false;
    }
  }

  /// The next page, when the user scrolls near the bottom.
  Future<void> _loadMoreFeed() async {
    if (_feedLoading || _feedLoadingMore || !_feedHasMore) return;
    final request = _feedRequest;
    setState(() => _feedLoadingMore = true);
    try {
      final page = await ApiService.getPosts(
        page: _feedPage + 1,
        filters: _filters,
      );
      if (!mounted || request != _feedRequest) return;
      setState(() {
        final known = _feedPosts.map((post) => post.storageKey).toSet();
        _feedPosts.addAll(
          page.posts.where((post) => !known.contains(post.storageKey)),
        );
        _feedPage = page.page;
        _feedTotal = page.total;
        _feedHasMore = page.hasMore && page.posts.isNotEmpty;
        _feedLoadingMore = false;
      });
    } catch (error) {
      if (!mounted || request != _feedRequest) return;
      setState(() => _feedLoadingMore = false);
      _message(error.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Loads the next page when the list is close to the bottom.
  bool _onFeedScroll(ScrollNotification notification) {
    // Only scrolls by the user (not layout changes) load more.
    final scrolled =
        notification is ScrollUpdateNotification ||
        notification is ScrollEndNotification;
    if (scrolled &&
        notification.metrics.axis == Axis.vertical &&
        notification.metrics.extentAfter < 600) {
      _loadMoreFeed();
    }
    return false;
  }

  void _onSearchChanged(String value) {
    setState(() => searchQuery = value);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 400),
      () => _reloadFeed(),
    );
  }

  void _clearSearchAndFilters() {
    _searchController.clear();
    _searchDebounce?.cancel();
    setState(() {
      searchQuery = '';
      activePlatform = 'All';
      selectedDeal = 'Any';
      selectedTypes = {};
      locality = '';
      _priceRange = _anyPrice;
      _videoOnly = false;
      _minBedrooms = 0;
      _minArea = null;
      _maxArea = null;
    });
    _reloadFeed();
  }

  /// Small loader at the end of the feed while the next page loads.
  Widget _feedFooter() {
    if (!_feedLoadingMore) {
      if (!_feedHasMore && !_feedLoading && _feedPosts.isNotEmpty) {
        final colors = Theme.of(context).colorScheme;
        final place = locality.isEmpty ? 'Kozhikode' : locality;
        return SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
            child: Column(
              children: [
                Text(
                  "You're all caught up",
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "That's every listing in $place for now.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return const SliverToBoxAdapter(child: SizedBox(height: 8));
    }
    return const SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.fromLTRB(0, 4, 0, 24),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
        ),
      ),
    );
  }

  /// First-page placeholders (card or grid shapes) or the error with
  /// Retry, in place of the list.
  Widget? _feedStatusSliver({bool grid = false}) {
    if (_feedLoading && _feedPosts.isEmpty) {
      return grid ? sliverGridSkeletons() : sliverCardSkeletons();
    }
    if (_feedError != null && _feedPosts.isEmpty) {
      final theme = Theme.of(context);
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.cloud_off_rounded,
                  size: 48,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 12),
                Text(
                  'Could not load posts',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _feedError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _reloadFeed,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return null;
  }

  Future<PropertyPost> _publishPost(
    PropertyPost post,
    List<XFile> images,
  ) async {
    final isNew = post.id == null;
    final savedPost = await ApiService.savePost(post, images);
    if (!mounted) return savedPost;
    setState(() {
      _userPosts.removeWhere((existing) => existing.id == savedPost.id);
      _userPosts.insert(0, savedPost);
      // A new post: go to Home to see it. An edit stays where you are.
      if (isNew) {
        selectedNav = 0;
        activePlatform = 'All';
      }
    });
    _reloadFeed(clear: false);
    return savedPost;
  }

  /// The Saved tab: from the account when logged in, otherwise the posts
  /// saved on this phone.
  Future<void> _loadSavedTab() async {
    setState(() {
      _savedLoading = _savedPosts.isEmpty;
      _savedError = null;
    });
    try {
      final posts = await _saved.fetchSavedPosts();
      if (!mounted) return;
      setState(() {
        _savedPosts = posts;
        _savedLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _savedLoading = false;
        _savedError = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _handleRefresh() async {
    final ok = await _reloadFeed(clear: false);
    if (!mounted) return;
    if (!ok) {
      if (_feedPosts.isNotEmpty && _feedError != null) _message(_feedError!);
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.refresh_rounded, color: Colors.white, size: 18),
              SizedBox(width: 8),
              Text('Feed refreshed with latest listings.'),
            ],
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF1E40AF),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _saved.keys.removeListener(_onSavedChanged);
    ApiService.blockListChanged.removeListener(_onBlockListChanged);
    ApiService.loggedInChanged.removeListener(_onBlockListChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Search and filters are applied by the server (see _filters).
    final allPosts = List<PropertyPost>.unmodifiable(_feedPosts);
    final filtered = allPosts;
    final feedStatus = _feedStatusSliver();

    Widget body;
    if (selectedNav == 1) {
      // Instagram Search View
      body = _searchView(filtered);
    } else if (selectedNav == 3) {
      // Saved Screen
      body = SavedScreen(
        posts: _savedPosts,
        onOpen: _showPost,
        onRemove: _toggleSaved,
        isLoading: _savedLoading,
        error: _savedError,
        onRefresh: _loadSavedTab,
        onBrowse: () => setState(() => selectedNav = 0),
      );
    } else if (selectedNav == 4) {
      // Instagram Profile Screen
      body = ProfileScreen(userPosts: _userPosts, onPublishPost: _publishPost);
    } else if (_topFeedMode == 'Following') {
      // Following Screen Feed
      body = _followingFeedView(allPosts);
    } else {
      // Nearby Screen Feed
      body = RefreshIndicator(
        color: Theme.of(context).colorScheme.primary,
        onRefresh: _handleRefresh,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onFeedScroll,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              _topBarSliver(),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _feedTabToggle(),
                      const SizedBox(height: 14),
                      // Areas. Property type, price and the rest are in Filters (Explore).
                      _localityPills(),
                    ],
                  ),
                ),
              ),
              if (feedStatus != null)
                feedStatus
              else if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.search_off_rounded,
                            size: 48,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant
                                .withValues(alpha: .65),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No matching posts found',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Try another keyword, property type or area.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextButton(
                            onPressed: _clearSearchAndFilters,
                            child: const Text('Clear search and filters'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final post = filtered[index];
                      return PropertyPostCard(
                        key: ValueKey(post.storageKey),
                        post: post,
                        isSaved: _isSaved(post),
                        onTap: () => _showPost(post),
                        onToggleSaved: () => _toggleSaved(post),
                      );
                    }, childCount: filtered.length),
                  ),
                ),
              _feedFooter(),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(child: body),
      bottomNavigationBar: _bottomNavigation(),
    );
  }

  /// Top bar: the logo in the middle, messages and the bell on the right.
  /// It slides away while you scroll down and comes back when you scroll up.
  /// (The area is chosen with the pills under it.)
  Widget _topBarSliver() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return SliverAppBar(
      floating: true,
      snap: true,
      automaticallyImplyLeading: false,
      backgroundColor: theme.scaffoldBackgroundColor,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      toolbarHeight: 56,
      centerTitle: true,
      // The PlotPost logo, in the middle. Light logo on dark, dark on light.
      title: Image.asset(
        dark
            ? 'assets/plotpost_logo_light.png'
            : 'assets/plotpost_logo_dark.png',
        height: 28,
        fit: BoxFit.contain,
        semanticLabel: 'PlotPost',
        errorBuilder: (_, _, _) => Text(
          'PlotPost',
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: colors.onSurface,
          ),
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Messages',
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const MessagesScreen())),
          icon: Icon(
            Icons.forum_outlined,
            size: 23,
            color: colors.onSurface,
          ),
        ),
        IconButton(
          tooltip: _unread > 0
              ? 'Notifications, $_unread unread'
              : 'Notifications',
          onPressed: _openNotifications,
          icon: Badge(
            isLabelVisible: _unread > 0,
            label: Text(_unread > 99 ? '99+' : '$_unread'),
            backgroundColor: const Color(0xFFEF4444),
            textColor: Colors.white,
            child: Icon(
              Icons.notifications_none_rounded,
              size: 24,
              color: colors.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  /// Nearby | Following, as a two-way switch.
  Widget _feedTabToggle() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    Widget option(String mode) {
      final selected = _topFeedMode == mode;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: mode,
          onTap: () => _switchFeed(mode),
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => _switchFeed(mode),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? (dark ? const Color(0xFF2A2A2A) : colors.surface)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                boxShadow: selected && !dark
                    ? const [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                mode,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? colors.onSurface : colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1A1A1A) : const Color(0xFFEFEAE3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: dark ? const Color(0x14FFFFFF) : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          option('Nearby'),
          const SizedBox(width: 4),
          option('Following'),
        ],
      ),
    );
  }

  static const List<String> _homeLocalities = [
    'Nadakkavu',
    'Eranhipalam',
    'West Hill',
    'Chevayur',
    'Mavoor Road',
  ];

  /// Areas: All areas, a few popular ones, and More (every area).
  Widget _localityPills() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final shown = [
      ..._homeLocalities,
      if (locality.isNotEmpty && !_homeLocalities.contains(locality)) locality,
    ];
    Widget pill(
      String label,
      bool selected,
      VoidCallback onTap, {
      IconData? icon,
    }) {
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          onTap: onTap,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            // The chosen area is a solid pill: white on dark, near-black on light.
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? colors.onSurface : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: selected
                      ? Colors.transparent
                      : (dark ? const Color(0x24FFFFFF) : colors.outline),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: colors.onSurfaceVariant),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? theme.scaffoldBackgroundColor
                          : colors.onSurface.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          pill('All areas', locality.isEmpty, () {
            if (locality.isEmpty) return;
            setState(() => locality = '');
            _reloadFeed();
          }),
          for (final place in shown)
            pill(place, locality == place, () {
              // Tap to show only this area, tap again for all of Kozhikode.
              setState(() => locality = locality == place ? '' : place);
              _reloadFeed();
            }),
          pill('More', false, _chooseLocation, icon: Icons.tune_rounded),
        ],
      ),
    );
  }

  /// Following: the latest posts from sellers you follow (and your own),
  /// from the server, with sellers to follow on top.
  Widget _followingFeedView(List<PropertyPost> allPosts) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sellersList = _suggestedSellers;

    Widget body;
    if (_followingLoggedIn == false) {
      body = SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: EmptyState(
            icon: Icons.people_outline_rounded,
            title: 'Log in to follow sellers',
            message: 'Follow agents and owners to see their new listings here first.',
            actionLabel: 'Log in',
            onAction: () async {
              final ok = await ensureLoggedIn(
                context,
                title: 'Log in to follow sellers',
                message: 'Follows are saved on your PlotPost account.',
              );
              if (ok && mounted) _loadFollowing();
            },
          ),
        ),
      );
    } else if (_followingLoading && _followingPosts.isEmpty) {
      body = sliverCardSkeletons();
    } else if (_followingError != null && _followingPosts.isEmpty) {
      body = SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: EmptyState(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load posts',
            message: _followingError!,
            actionLabel: 'Try again',
            onAction: _loadFollowing,
          ),
        ),
      );
    } else if (_followingPosts.isEmpty) {
      body = const SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: EdgeInsets.all(24),
          child: EmptyState(
            icon: Icons.person_add_alt_1_outlined,
            title: 'Nothing from sellers you follow yet',
            message: 'Follow sellers from their profile, or from the list above, to see their new listings here.',
          ),
        ),
      );
    } else {
      body = SliverPadding(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 20),
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            final post = _followingPosts[index];
            return PropertyPostCard(
              key: ValueKey('following-${post.storageKey}'),
              post: post,
              isSaved: _isSaved(post),
              onTap: () => _showPost(post),
              onToggleSaved: () => _toggleSaved(post),
            );
          }, childCount: _followingPosts.length),
        ),
      );
    }

    return RefreshIndicator(
      color: theme.colorScheme.primary,
      onRefresh: () async {
        await Future.wait([_loadFollowing(), _loadSuggestedSellers()]);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          _topBarSliver(),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _feedTabToggle(),
                  const SizedBox(height: 16),
                  if (_loadingSellers || sellersList.isNotEmpty) ...[
                    Text(
                      'Sellers to follow',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 92,
                      child: _loadingSellers
                          ? const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                for (final seller in sellersList)
                                  _sellerChip(seller, theme, isDark),
                              ],
                            ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ],
              ),
            ),
          ),
          body,
        ],
      ),
    );
  }

  /// One suggested seller: tap the photo for their profile; the round
  /// button follows or unfollows.
  Widget _sellerChip(
    Map<String, dynamic> seller,
    ThemeData theme,
    bool isDark,
  ) {
    final name = seller['name']?.toString() ?? '';
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final initials = parts.isEmpty
        ? 'P'
        : (parts.length > 1 ? '${parts[0][0]}${parts[1][0]}' : parts[0][0])
              .toUpperCase();
    final isFollowing = _followedSellers.contains(name);
    final sellerId =
        seller['_id']?.toString() ?? seller['id']?.toString() ?? '';
    return SizedBox(
      width: 76,
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Semantics(
                button: true,
                label: 'Open $name',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: sellerId.isEmpty
                      ? null
                      : () async {
                          await openSellerProfile(
                            context,
                            userId: sellerId,
                            name: name,
                          );
                          if (mounted) _loadSuggestedSellers();
                        },
                  child: CircleAvatar(
                    radius: 26,
                    backgroundColor: isDark
                        ? const Color(0xFF242424)
                        : const Color(0xFFF3EFE9),
                    child: Text(
                      initials,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -10,
                bottom: -10,
                child: IconButton(
                  tooltip: isFollowing ? 'Unfollow $name' : 'Follow $name',
                  onPressed: () => _toggleFollowUser(seller),
                  style: IconButton.styleFrom(minimumSize: const Size(40, 40)),
                  icon: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      gradient: isFollowing ? null : plotPostPrimaryGradient,
                      color: isFollowing ? theme.colorScheme.surface : null,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.scaffoldBackgroundColor,
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      isFollowing ? Icons.check_rounded : Icons.add_rounded,
                      size: 14,
                      color: isFollowing
                          ? theme.colorScheme.onSurface
                          : plotPostOnAccent,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: isFollowing ? FontWeight.w600 : FontWeight.w500,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  /// Explore: search, filters as removable chips, and the results as a
  /// two-column grid (or the full cards, with the list switch).
  Widget _searchView(List<PropertyPost> filtered) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final feedStatus = _feedStatusSliver(grid: _exploreGrid);
    final active = _activeFilters();
    final hairline = dark ? const Color(0x14FFFFFF) : colors.outline;
    final field = dark ? const Color(0xFF1A1A1A) : colors.surface;

    Widget viewSwitch(bool grid, IconData icon, String label) {
      final selected = _exploreGrid == grid;
      return IconButton(
        tooltip: label,
        isSelected: selected,
        onPressed: selected ? null : () => setState(() => _exploreGrid = grid),
        icon: Icon(icon, size: 20),
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 40),
          foregroundColor: colors.onSurfaceVariant,
          disabledForegroundColor: colors.onSurface,
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: dark
              ? const Color(0xFF2A2A2A)
              : const Color(0xFFEFEAE3),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      );
    }

    return RefreshIndicator(
      color: colors.primary,
      onRefresh: _handleRefresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onFeedScroll,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            onSubmitted: (_) {
                              _searchDebounce?.cancel();
                              _reloadFeed();
                            },
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: 'Search places, types or sellers',
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                color: colors.onSurfaceVariant,
                                size: 20,
                              ),
                              suffixIcon: searchQuery.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      icon: Icon(
                                        Icons.close_rounded,
                                        color: colors.onSurfaceVariant,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        _onSearchChanged('');
                                      },
                                    ),
                              filled: true,
                              fillColor: field,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: hairline),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: colors.primary,
                                  width: 1.4,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton(
                            tooltip: active.isEmpty
                                ? 'Filters'
                                : 'Filters, ${active.length} on',
                            onPressed: _showFilters,
                            style: IconButton.styleFrom(
                              backgroundColor: field,
                              side: BorderSide(
                                color: active.isEmpty
                                    ? hairline
                                    : colors.primary,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: Badge(
                              isLabelVisible: active.isNotEmpty,
                              label: Text('${active.length}'),
                              backgroundColor: colors.primary,
                              textColor: plotPostOnAccent,
                              child: Icon(
                                Icons.tune_rounded,
                                size: 20,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (active.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 34,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final filter in active)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InputChip(
                                  label: Text(filter.label),
                                  onDeleted: filter.remove,
                                  deleteButtonTooltipMessage:
                                      'Remove ${filter.label}',
                                  deleteIcon: const Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                  ),
                                  onPressed: _showFilters,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.padded,
                                  backgroundColor: colors.primary.withValues(
                                    alpha: dark ? 0.16 : 0.10,
                                  ),
                                  side: BorderSide(
                                    color: colors.primary.withValues(
                                      alpha: 0.6,
                                    ),
                                  ),
                                  labelStyle: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: plotPostTextAccent(
                                      context,
                                      colors.primary,
                                    ),
                                  ),
                                ),
                              ),
                            if (active.length > 1)
                              TextButton(
                                onPressed: _clearSearchAndFilters,
                                child: const Text('Clear all'),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _feedLoading && _feedPosts.isEmpty
                                ? 'Searching…'
                                : _feedTotal == 1
                                ? '1 property'
                                : '$_feedTotal properties',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: field,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: hairline),
                          ),
                          child: Row(
                            children: [
                              viewSwitch(true, Icons.grid_view_rounded, 'Grid'),
                              viewSwitch(
                                false,
                                Icons.view_agenda_outlined,
                                'List',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (feedStatus != null)
              feedStatus
            else if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.search_off_rounded,
                          size: 44,
                          color: colors.onSurfaceVariant.withValues(
                            alpha: 0.65,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No matching properties',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Try another word, or remove a filter.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (active.isNotEmpty || searchQuery.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          TextButton(
                            onPressed: _clearSearchAndFilters,
                            child: const Text('Clear search and filters'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              )
            else if (_exploreGrid)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 12,
                    childAspectRatio: exploreTileAspectRatio,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final post = filtered[index];
                    return ExploreTile(
                      key: ValueKey('tile-${post.storageKey}'),
                      post: post,
                      isSaved: _isSaved(post),
                      onTap: () => _showPost(post),
                      onToggleSaved: () => _toggleSaved(post),
                    );
                  }, childCount: filtered.length),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(0, 6, 0, 20),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final post = filtered[index];
                    return PropertyPostCard(
                      key: ValueKey(post.storageKey),
                      post: post,
                      isSaved: _isSaved(post),
                      onTap: () => _showPost(post),
                      onToggleSaved: () => _toggleSaved(post),
                    );
                  }, childCount: filtered.length),
                ),
              ),
            _feedFooter(),
          ],
        ),
      ),
    );
  }

  /// The filters that are on, each with a way to turn it off (Explore chips).
  List<({String label, VoidCallback remove})> _activeFilters() {
    void change(VoidCallback update) {
      setState(update);
      _reloadFeed();
    }

    String lakhs(double value) => value >= 100
        ? '₹${(value / 100).toStringAsFixed(value % 100 == 0 ? 0 : 1)} Cr'
        : '₹${value.round()} L';

    final filters = <({String label, VoidCallback remove})>[];
    if (selectedDeal != 'Any') {
      filters.add((
        label: selectedDeal,
        remove: () => change(() => selectedDeal = 'Any'),
      ));
    }
    for (final type in selectedTypes) {
      filters.add((
        label: type,
        remove: () =>
            change(() => selectedTypes = {...selectedTypes}..remove(type)),
      ));
    }
    if (locality.isNotEmpty) {
      filters.add((label: locality, remove: () => change(() => locality = '')));
    }
    final priceOn = selectedDeal != 'For rent' && _priceRange != _anyPrice;
    if (priceOn) {
      final low = _priceRange.start > _anyPrice.start;
      final high = _priceRange.end < _anyPrice.end;
      final label = low && high
          ? '${lakhs(_priceRange.start)} – ${lakhs(_priceRange.end)}'
          : low
          ? 'From ${lakhs(_priceRange.start)}'
          : 'Up to ${lakhs(_priceRange.end)}';
      filters.add((
        label: label,
        remove: () => change(() => _priceRange = _anyPrice),
      ));
    }
    if (_minBedrooms > 0) {
      filters.add((
        label: '$_minBedrooms+ BHK',
        remove: () => change(() => _minBedrooms = 0),
      ));
    }
    final minArea = _minArea, maxArea = _maxArea;
    if (minArea != null || maxArea != null) {
      final label = minArea != null && maxArea != null
          ? '${plainNumber(minArea)} – ${plainNumber(maxArea)} $_areaUnit'
          : minArea != null
          ? 'From ${plainNumber(minArea)} $_areaUnit'
          : 'Up to ${plainNumber(maxArea!)} $_areaUnit';
      filters.add((
        label: label,
        remove: () => change(() {
          _minArea = null;
          _maxArea = null;
        }),
      ));
    }
    if (_videoOnly) {
      filters.add((
        label: 'Videos only',
        remove: () => change(() => _videoOnly = false),
      ));
    }
    if (activePlatform != 'All') {
      filters.add((
        label: activePlatform,
        remove: () => change(() => activePlatform = 'All'),
      ));
    }
    return filters;
  }

  void _openCreatePost() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreatePostScreen(onPublish: _publishPost),
      ),
    );
  }

  Widget _bottomNavigation() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;

    final items = [
      (Icons.home_rounded, Icons.home_outlined, 'Home'),
      (Icons.grid_view_rounded, Icons.grid_view_outlined, 'Explore'),
      (Icons.add_rounded, Icons.add_rounded, 'New post'),
      (Icons.bookmark_rounded, Icons.bookmark_border_rounded, 'Saved'),
      (Icons.person_rounded, Icons.person_outline_rounded, 'Profile'),
    ];

    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF0E0E0E) : colors.surface,
        border: Border(
          top: BorderSide(
            color: dark ? const Color(0x14FFFFFF) : colors.outline,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: List.generate(items.length, (index) {
              final item = items[index];
              final selected = selectedNav == index;

              // New post: the one orange button in the bar.
              if (index == 2) {
                return Expanded(
                  child: Semantics(
                    button: true,
                    label: 'New post',
                    onTap: _openCreatePost,
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        _openCreatePost();
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Center(
                        child: Container(
                          width: 52,
                          height: 38,
                          decoration: BoxDecoration(
                            gradient: plotPostPrimaryGradient,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            color: plotPostOnAccent,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }

              void select() {
                HapticFeedback.lightImpact();
                setState(() => selectedNav = index);
                if (index == 3) _loadSavedTab();
              }

              final color = selected
                  ? colors.onSurface
                  : colors.onSurfaceVariant;
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: selected,
                  label: item.$3,
                  onTap: select,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: select,
                    highlightColor: Colors.transparent,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          selected ? item.$1 : item.$2,
                          size: 24,
                          color: color,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.$3,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  void _chooseLocation() async {
    // Returned by the GPS tile; the lookup runs after the sheet closes.
    const useGps = '\u0000gps';
    // "" = everywhere; a district name = that whole district; else one area.
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final maxHeight = MediaQuery.of(context).size.height * 0.8;

    Widget placeTile(
      BuildContext modalContext, {
      required String value,
      required String label,
      required bool isDistrict,
    }) {
      final isSelected = value == locality;
      return ListTile(
        dense: !isDistrict,
        contentPadding: EdgeInsets.only(left: isDistrict ? 8 : 36, right: 8),
        leading: Icon(
          isDistrict ? Icons.map_outlined : Icons.location_on_outlined,
          color: isSelected
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
          size: 20,
        ),
        title: Text(
          label,
          style: TextStyle(
            fontSize: isDistrict ? 14.5 : 14,
            fontWeight: isSelected || isDistrict
                ? FontWeight.w800
                : FontWeight.w600,
            color: isSelected
                ? plotPostTextAccent(context, theme.colorScheme.primary)
                : theme.colorScheme.onSurface,
          ),
        ),
        trailing: isSelected
            ? Icon(
                Icons.check_circle_rounded,
                color: theme.colorScheme.primary,
                size: 20,
              )
            : null,
        onTap: () => Navigator.pop(modalContext, value),
      );
    }

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: theme.colorScheme.surface,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (modalContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Text(
                        'Select Location',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Kerala',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                // Finds the area from the phone's location.
                InkWell(
                  onTap: () => Navigator.pop(modalContext, useGps),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF262626)
                          : const Color(0xFFEFEFEF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.my_location_rounded,
                          color: theme.colorScheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Use current GPS location',
                          style: TextStyle(
                            fontSize: 13.5,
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
                ),
                const SizedBox(height: 12),
                Divider(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.5,
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      placeTile(
                        modalContext,
                        value: '',
                        label: 'All areas',
                        isDistrict: true,
                      ),
                      for (final entry in keralaLocalities.entries) ...[
                        placeTile(
                          modalContext,
                          value: entry.key,
                          label: allOf(entry.key),
                          isDistrict: true,
                        ),
                        for (final area in entry.value)
                          placeTile(
                            modalContext,
                            value: area,
                            label: '$area, ${entry.key}',
                            isDistrict: false,
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    var next = choice;
    if (choice == useGps) {
      _message('Finding your area…');
      final found = await detectCurrentArea();
      if (!mounted) return;
      _message(found.message);
      if (found.place == null) return;
      next = found.place!;
    }
    if (next == locality) return;
    setState(() => locality = next);
    _reloadFeed();
  }

  Future<void> _showFilters() async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => FilterScreen(
          initialPlatform: activePlatform,
          initialDeal: selectedDeal,
          initialTypes: selectedTypes,
          // "" = everywhere (shown as all of Kozhikode); a district name =
          // that whole district; anything else = one area.
          initialLocality: locality.isEmpty
              ? allOf(defaultDistrict)
              : keralaLocalities.containsKey(locality)
              ? allOf(locality)
              : locality,
          initialPriceRange: _priceRange,
          initialVideoOnly: _videoOnly,
          initialMinBedrooms: _minBedrooms,
          initialMinArea: _minArea,
          initialMaxArea: _maxArea,
          initialAreaUnit: _areaUnit,
          countResults: _countMatches,
        ),
      ),
    );

    if (result != null && mounted) {
      final choice = _choiceFrom(result);
      setState(() {
        activePlatform = choice.platform;
        selectedDeal = choice.deal;
        selectedTypes = choice.types;
        locality = choice.locality;
        _priceRange = choice.priceRange;
        _videoOnly = choice.videoOnly;
        _minBedrooms = choice.minBedrooms;
        _minArea = choice.minArea;
        _maxArea = choice.maxArea;
        _areaUnit = choice.areaUnit;
      });
      // Results come from the server, starting again at page 1.
      _reloadFeed();
    }
  }

  void _showPost(PropertyPost post) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ValueListenableBuilder<Set<String>>(
          valueListenable: _saved.keys,
          builder: (context, keys, _) => PropertyDetailsScreen(
            post: post,
            isSaved: keys.contains(post.storageKey),
            fallbackLocation: locality.isEmpty ? 'Kozhikode' : locality,
            onToggleSaved: () => _toggleSaved(post),
            onShowInterest: () => _openShowInterest(post),
          ),
        ),
      ),
    );
  }

  /// Guests are asked to log in first; the form opens after logging in.
  void _openShowInterest(PropertyPost post) {
    openShowInterest(context, post);
  }

  Future<void> _toggleSaved(PropertyPost post) async {
    final wasSaved = _isSaved(post);
    final error = await _saved.toggle(post);
    if (!mounted) return;
    if (error != null) {
      _message(error);
      return;
    }
    if (wasSaved) {
      setState(() {
        _savedPosts.removeWhere((saved) => saved.storageKey == post.storageKey);
      });
    } else if (selectedNav == 3) {
      _loadSavedTab();
    }
    _message(
      wasSaved ? 'Property removed from saved posts.' : 'Property saved.',
    );
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}
