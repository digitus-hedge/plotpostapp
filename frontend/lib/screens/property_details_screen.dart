import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import '../services/property_video_playback.dart';
import '../services/saved_posts_store.dart';
import '../theme/app_colors.dart';
import '../theme/property_icon_helper.dart';
import '../utils/image_urls.dart';
import '../utils/video_links.dart';
import '../widgets/details_video.dart';
import '../widgets/embed_player.dart';
import '../widgets/property_image.dart';
import '../widgets/report_post_modal.dart';
import '../widgets/share_post_modal_sheet.dart';
import '../widgets/login_prompt.dart';
import '../widgets/safety_actions.dart';
import '../widgets/video_player_widget.dart';
import 'image_viewer_screen.dart';
import 'seller_profile_screen.dart';
import 'show_interest_screen.dart';

class PropertyDetailsScreen extends StatefulWidget {
  const PropertyDetailsScreen({
    super.key,
    required this.post,
    required this.isSaved,
    required this.onToggleSaved,
    required this.onShowInterest,
    this.fallbackLocation = '',
  });

  final PropertyPost post;
  final bool isSaved;
  final VoidCallback onToggleSaved;
  final VoidCallback onShowInterest;
  final String fallbackLocation;

  @override
  State<PropertyDetailsScreen> createState() => _PropertyDetailsScreenState();
}

class _PropertyDetailsScreenState extends State<PropertyDetailsScreen> {
  /// The post shown. Starts as the copy the list had and is replaced by the
  /// server's copy after logging in (phone numbers are hidden from guests).
  late PropertyPost _post = widget.post;
  bool _loadingPhone = false;

  final PageController _galleryController = PageController();
  int _currentImage = 0;

  /// How tall the photos (and video) at the top are before scrolling.
  static const double _headerHeight = 400;

  /// The property's own video (uploaded, or a link to a video file), played
  /// first at the top. Null without one.
  PropertyVideoPlayback? _playback;
  final ScrollController _scroll = ScrollController();
  bool _topInView = true;
  ValueListenable<bool>? _tickerMode; // false while another screen is on top
  bool _isFollowing = false;
  bool _isLoadingFollow = false;

  /// The logged-in user's id (null for guests): no Report / Block on your
  /// own listings.
  String? _myId;

  @override
  void initState() {
    super.initState();
    final videoUrl = playableVideoUrl(widget.post);
    if (videoUrl != null) _playback = PropertyVideoPlayback(videoUrl);
    _scroll.addListener(_onScroll);
    ApiService.currentUserId().then((id) {
      if (mounted) setState(() => _myId = id);
      // This copy was loaded before logging in: get the full one.
      if (id != null && _post.phoneHidden) _reloadPost();
    });
  }

  /// Gets the latest copy of the post from the server.
  Future<void> _reloadPost() async {
    final id = _post.id;
    if (id == null) return;
    try {
      final fresh = await ApiService.getPost(id);
      if (mounted) setState(() => _post = fresh);
    } catch (_) {
      // Keep showing the copy we have.
    }
  }

  /// Guests: log in, then show the number (and call, from the Call button).
  Future<void> _unlockPhone({bool thenCall = false}) async {
    if (_loadingPhone) return;
    final loggedIn = await ensureLoggedIn(
      context,
      title: 'Log in to see the number',
      message: "Sellers' phone numbers are shown to people with a PlotPost account. It only takes a minute.",
    );
    if (!loggedIn || !mounted) return;
    setState(() => _loadingPhone = true);
    await _reloadPost();
    if (!mounted) return;
    setState(() => _loadingPhone = false);
    if (!_hasPhone) {
      _message('Could not load the phone number. Please try again.');
    } else if (thenCall) {
      await _callSeller();
    }
  }

  bool get _canOpenProfile => (_post.sellerUserId ?? '').isNotEmpty;

  bool get _isMine => _myId != null && _myId == _post.sellerUserId;

  /// Sold, rented or expired: buyers can't send interest any more.
  bool get _unavailable => _post.isSold || _post.isRented || _post.isExpired;

  bool _changingStatus = false;

  /// Your own listing: Renew (expired) or Mark as active (sold / rented).
  Future<void> _bringBack() async {
    final id = _post.id;
    if (id == null || _changingStatus) return;
    setState(() => _changingStatus = true);
    final result = _post.isExpired
        ? await ApiService.renewPost(id)
        : await ApiService.setPostStatus(id, 'active');
    if (!mounted) return;
    setState(() => _changingStatus = false);
    _message(result['message']?.toString() ?? 'Saved.');
    if (result['success'] == true) await _reloadPost();
  }

  Widget _ownerNotice(ColorScheme colors) {
    final expired = _post.isExpired;
    final text = expired
        ? 'This listing has expired, so it isn\'t shown in the feed. Renew it to show it for another 90 days.'
        : 'You marked this listing as ${_post.isSold ? 'sold' : 'rented'}, so it isn\'t shown in the feed.';
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 20,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: colors.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _changingStatus ? null : _bringBack,
            child: Text(expired ? 'Renew' : 'Mark active'),
          ),
        ],
      ),
    );
  }

  void _openSellerProfile() {
    final id = _post.sellerUserId;
    if (id == null || id.isEmpty) return;
    openSellerProfile(context, userId: id, name: _post.seller);
  }

  bool get _canReportSeller {
    final sellerId = _post.sellerUserId;
    return sellerId != null && sellerId.isNotEmpty && sellerId != _myId;
  }

  /// Seller card ⋮ menu: Report seller / Block seller.
  Future<void> _onSellerMenu(String action) async {
    final sellerId = _post.sellerUserId;
    if (sellerId == null) return;
    if (action == 'report') {
      await reportPerson(context, userId: sellerId, name: _post.seller);
      return;
    }
    final blocked = await blockPerson(
      context,
      userId: sellerId,
      name: _post.seller,
    );
    // Their listings are hidden now, so leave this page.
    if (blocked && mounted) Navigator.of(context).maybePop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerMode = TickerMode.getNotifier(context);
    if (!identical(tickerMode, _tickerMode)) {
      _tickerMode?.removeListener(_onScreenShownChanged);
      _tickerMode = tickerMode..addListener(_onScreenShownChanged);
      _onScreenShownChanged();
    }
  }

  /// Another screen opened on top (or closed): pause or carry on the video.
  /// This is told in the middle of a rebuild, so it's done just after.
  void _onScreenShownChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playback?.screenShown = _tickerMode?.value ?? true;
    });
  }

  /// The video pauses once the top of the screen is mostly scrolled away.
  void _onScroll() {
    final inView = _scroll.offset < _headerHeight * .6;
    if (inView == _topInView) return;
    _topInView = inView;
    _updateVideoShown();
  }

  void _updateVideoShown() =>
      _playback?.shown = _topInView && _currentImage == 0;

  /// The video on its own, filling the screen: sideways for a wide video,
  /// without the status bar. Both come back after.
  Future<void> _openFullScreen() async {
    final playback = _playback;
    final controller = playback?.controller;
    if (playback == null || controller == null) return;
    final size = controller.value.size;
    playback.fullScreen = true;
    final closed = Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => FullScreenVideoScreen(playback: playback),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
      ),
    );
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (size.width > size.height) {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    await closed;
    // Back to the app's usual way up (an empty list), with the status bar.
    await SystemChrome.setPreferredOrientations(const []);
    await SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    playback.fullScreen = false;
  }

  @override
  void dispose() {
    _tickerMode?.removeListener(_onScreenShownChanged);
    _playback?.dispose();
    _scroll.dispose();
    _galleryController.dispose();
    super.dispose();
  }

  Future<void> _toggleFollow() async {
    final sellerId = _post.sellerUserId;
    if (sellerId == null || sellerId.isEmpty || _isLoadingFollow) {
      _message('Seller profile is not available for following.');
      return;
    }
    setState(() => _isLoadingFollow = true);
    final next = !_isFollowing;
    try {
      final success = await ApiService.toggleFollow(sellerId, next);
      if (mounted) {
        setState(() {
          _isFollowing = success ? next : _isFollowing;
          _isLoadingFollow = false;
        });
        _message(
          _isFollowing
              ? 'Following ${_post.seller}'
              : 'Unfollowed ${_post.seller}',
        );
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingFollow = false);
    }
  }

  // ---------- data helpers ----------

  String get _location {
    final location = _post.location.trim();
    if (location.isNotEmpty) return location;
    if (widget.fallbackLocation.trim().isNotEmpty) {
      return '${widget.fallbackLocation}, Kozhikode, Kerala';
    }
    return 'Location not specified';
  }

  String get _price {
    final price = _post.price.trim();
    return price.isEmpty ? 'Price on request' : price;
  }

  bool get _hasPhone => _post.sellerPhone.trim().isNotEmpty;
  bool get _hasSocialLink => _post.socialUrl.trim().isNotEmpty;

  IconData get _platformIcon =>
      PropertyIconHelper.getPlatformIcon(_post.platform);

  // ---------- actions ----------

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _copy(String text, String confirmation) async {
    await Clipboard.setData(ClipboardData(text: text));
    _message(confirmation);
  }

  Future<void> _openSocialLink() async {
    final uri = Uri.tryParse(_post.socialUrl.trim());
    if (uri == null || !uri.hasScheme) {
      _message('This link is not valid.');
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) _message('Could not open the original post.');
    } catch (_) {
      _message('Could not open the original post.');
    }
  }

  Future<void> _callSeller() async {
    final number = _post.sellerPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (number.isEmpty) return;
    try {
      final opened = await launchUrl(Uri(scheme: 'tel', path: number));
      if (!opened) _message('Could not open the phone app.');
    } catch (_) {
      _message('Could not open the phone app.');
    }
  }

  void _copyListingSummary() {
    final post = _post;
    final lines = <String>[
      post.title,
      '$_price · ${post.type} · ${post.deal}',
      _location,
      if (post.area.trim().isNotEmpty) 'Area: ${post.area.trim()}',
      if (_hasSocialLink) post.socialUrl.trim(),
    ];
    _copy(lines.join('\n'), 'Listing details copied.');
  }

  void _openViewer(int index) {
    final paths = _galleryPhotos;
    if (paths.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImageViewerScreen(paths: paths, initialIndex: index),
      ),
    );
  }

  // ---------- small widgets ----------

  Widget _galleryPlaceholder() {
    return Container(
      color: _post.color,
      child: Center(
        child: Icon(
          _post.video
              ? Icons.play_circle_outline_rounded
              : Icons.apartment_rounded,
          color: Colors.white,
          size: 76,
        ),
      ),
    );
  }

  /// The photos at the top, after the video if there is one. With the
  /// property's own video, a link post's picture is only that video's
  /// thumbnail, so it's left out (as on the card).
  List<String> get _galleryPhotos {
    final post = _post;
    if (_playback != null && post.socialUrl.trim().isNotEmpty) return const [];
    return post.imagePaths;
  }

  bool _isVideoUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('youtube.com') ||
        lower.contains('youtu.be') ||
        lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.3gp') ||
        (lower.contains('cloudinary.com/') && lower.contains('/video/'));
  }

  Widget _galleryImage(int index) {
    final directUrl = _post.videoUrl.isNotEmpty
        ? _post.videoUrl
        : (_post.socialUrl.isNotEmpty ? _post.socialUrl : '');
    if (_post.video && directUrl.isNotEmpty && _isVideoUrl(directUrl)) {
      return VideoPlayerWidget(videoUrl: directUrl);
    }
    final paths = _galleryPhotos;
    if (paths.isEmpty) return _galleryPlaceholder();
    final path = paths[index];
    if (_isVideoUrl(path)) {
      return VideoPlayerWidget(videoUrl: path);
    }
    return PropertyImage(
      path: path,
      fit: BoxFit.cover,
      width: double.infinity,
      cacheWidth: 1080,
      errorBuilder: (_, _, _) => _galleryPlaceholder(),
    );
  }

  Widget _circleAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    String? assetPath,
    Color? assetColor,
    Color color = Colors.white,
  }) {
    return Material(
      color: Colors.black.withValues(alpha: .36),
      elevation: 5,
      shadowColor: Colors.black.withValues(alpha: .45),
      shape: CircleBorder(
        side: BorderSide(color: Colors.white.withValues(alpha: .32)),
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size(42, 42),
          padding: const EdgeInsets.all(10),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: assetPath == null
            ? Icon(
                icon,
                size: 20,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: .35),
                    blurRadius: 5,
                  ),
                ],
              )
            : Image.asset(
                assetPath,
                width: 20,
                height: 20,
                color: assetColor ?? (color != Colors.white ? color : null),
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => Icon(
                  icon,
                  size: 20,
                  shadows: [
                    Shadow(
                      color: Colors.black.withValues(alpha: .35),
                      blurRadius: 5,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _tag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: .3), width: 0.8),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    );
  }

  Widget _specification(IconData icon, String label, String value) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _gallery() {
    final post = _post;
    final playback = _playback;
    final photos = _galleryPhotos;
    // The pages to swipe: the video (if there is one), then the photos.
    final videoPages = playback == null ? 0 : 1;
    final pageCount = videoPages + photos.length;
    final shownPages = pageCount == 0 ? 1 : pageCount;
    final current = _currentImage < shownPages ? _currentImage : 0;
    final onVideoPage = playback != null && current == 0;

    // Soft shade at the bottom of a photo, so the counter and dots read.
    Widget shaded(Widget photo) => Stack(
      fit: StackFit.expand,
      children: [
        photo,
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.center,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: .45),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          controller: _galleryController,
          itemCount: shownPages,
          onPageChanged: (index) {
            setState(() => _currentImage = index);
            _updateVideoShown();
          },
          itemBuilder: (_, index) {
            if (index < videoPages) {
              return DetailsVideo(
                playback: playback!,
                poster: post.videoPoster.isNotEmpty
                    ? post.videoPoster
                    : listingPhoto(post),
                fallback: _galleryPlaceholder(),
                onFullScreen: _openFullScreen,
              );
            }
            final photoIndex = index - videoPages;
            return GestureDetector(
              onTap: photos.isNotEmpty ? () => _openViewer(photoIndex) : null,
              child: shaded(_galleryImage(photoIndex)),
            );
          },
        ),
        // The video has its own buttons along the bottom: no counter there.
        if (!onVideoPage)
          Positioned(
            left: 18,
            bottom: 18,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .62),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (photos.isNotEmpty) ...[
                      const Icon(
                        Icons.zoom_out_map_rounded,
                        color: Colors.white,
                        size: 13,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      photos.isNotEmpty
                          ? '${current + 1} / $pageCount'
                          : (post.video ? 'Video listing' : 'No photos yet'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (pageCount > 1)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 180),
            right: 18,
            // Above the video's buttons on the video page.
            bottom: onVideoPage ? 60 : 24,
            child: IgnorePointer(
              child: Row(
                children: List.generate(
                  pageCount,
                  (index) => AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.only(left: 4),
                    width: current == index ? 17 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(
                        alpha: current == index ? 1 : .55,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(color: Color(0x40000000), blurRadius: 4),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sellerCard() {
    final colors = Theme.of(context).colorScheme;
    final post = _post;
    return Container(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _canOpenProfile ? _openSellerProfile : null,
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: colors.secondaryContainer,
                        child: Icon(
                          Icons.person_outline_rounded,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              post.seller,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Shared via ${post.platform} · ${post.age}',
                              style: TextStyle(
                                color: colors.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                            if (_canOpenProfile) ...[
                              const SizedBox(height: 3),
                              Text(
                                'View profile',
                                style: TextStyle(
                                  color: colors.primary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 32,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: _isFollowing
                        ? colors.primary
                        : Colors.transparent,
                    foregroundColor: _isFollowing
                        ? colors.onPrimary
                        : colors.primary,
                    side: BorderSide(color: colors.primary),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: _isLoadingFollow ? null : _toggleFollow,
                  child: Text(
                    _isFollowing ? 'Following' : 'Follow',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (_canReportSeller)
                PopupMenuButton<String>(
                  tooltip: 'More',
                  icon: const Icon(Icons.more_vert_rounded, size: 20),
                  onSelected: _onSellerMenu,
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'report',
                      child: ListTile(
                        leading: Icon(Icons.flag_outlined),
                        title: Text('Report seller'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'block',
                      child: ListTile(
                        leading: Icon(Icons.block_rounded),
                        title: Text('Block seller'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_hasPhone) ...[
            Row(
              children: [
                Icon(
                  Icons.phone_outlined,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    post.sellerPhone.trim(),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () =>
                      _copy(post.sellerPhone.trim(), 'Phone number copied.'),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copy'),
                ),
              ],
            ),
          ] else if (post.phoneNeedsLogin)
            Row(
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Phone number hidden',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  onPressed: _loadingPhone ? null : () => _unlockPhone(),
                  icon: _loadingPhone
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.login_rounded, size: 16),
                  label: const Text('Log in to see'),
                ),
              ],
            )
          else
            Text(
              'The seller has not shared a phone number. Use “Show interest” to send an enquiry.',
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 12,
                height: 1.45,
              ),
            ),
        ],
      ),
    );
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    final post = _post;
    final colors = Theme.of(context).colorScheme;
    // A YouTube, Facebook or Instagram post (without the seller's own copy
    // of the video) plays in that site's own player, under the top bar:
    // nothing may sit on top of those players.
    final embed = _playback == null ? embedFor(post) : null;
    final description = post.description.trim().isEmpty
        ? 'The seller has not added a description for this property yet.'
        : post.description.trim();

    final specs = <(IconData, String, String)>[
      (
        PropertyIconHelper.getPropertyTypeIcon(post.type),
        'Property type',
        post.type,
      ),
      (PropertyIconHelper.getDealIcon(post.deal), 'Listing', post.deal),
      if (post.area.trim().isNotEmpty)
        (PropertyIconHelper.areaIcon, 'Area', post.area.trim()),
      if (post.bedrooms.trim().isNotEmpty)
        (PropertyIconHelper.bedroomIcon, 'Bedrooms', post.bedrooms.trim()),
      if (post.bathrooms.trim().isNotEmpty)
        (PropertyIconHelper.bathroomIcon, 'Bathrooms', post.bathrooms.trim()),
      (_platformIcon, 'Shared on', post.platform),
      (PropertyIconHelper.ageIcon, 'Posted', post.age),
    ];

    return PopScope(
      // Closing: stop the video now, not after the screen has slid away.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _playback?.leave();
      },
      child: Scaffold(
        body: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: embed == null ? _headerHeight : null,
              backgroundColor: colors.surface,
              surfaceTintColor: Colors.transparent,
              leading: Padding(
                padding: const EdgeInsets.all(7),
                child: _circleAction(
                  tooltip: 'Back',
                  icon: Icons.arrow_back_rounded,
                  onPressed: () => Navigator.maybePop(context),
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: _circleAction(
                    tooltip: 'Share listing',
                    icon: Icons.ios_share_rounded,
                    assetPath: 'assets/share.png',
                    assetColor: Colors.white,
                    onPressed: () => showSharePostModalSheet(context, _post),
                  ),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: _circleAction(
                    tooltip: 'Report listing',
                    icon: Icons.flag_rounded,
                    assetPath: 'assets/report.png',
                    assetColor: const Color(0xFFFF5252),
                    color: const Color(0xFFFF5252),
                    onPressed: () => showReportPostModal(context, _post),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 9, top: 7, bottom: 7),
                  child: _circleAction(
                    tooltip: widget.isSaved
                        ? 'Remove saved property'
                        : 'Save property',
                    icon: widget.isSaved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: widget.isSaved
                        ? const Color(0xFFE3C98F)
                        : Colors.white,
                    onPressed: widget.onToggleSaved,
                  ),
                ),
              ],
              flexibleSpace: embed == null
                  ? FlexibleSpaceBar(background: _gallery())
                  : null,
            ),
            if (embed != null)
              SliverToBoxAdapter(
                child: EmbedPlayer(
                  embed: embed,
                  cover: listingPhoto(post),
                  fallback: _galleryPlaceholder(),
                  onOpenOriginal: _openSocialLink,
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (post.isSold) _tag('Sold', const Color(0xFFD32F2F)),
                        if (post.isRented)
                          _tag('Rented', const Color(0xFFE67E22)),
                        if (post.isExpired)
                          _tag('Expired', colors.onSurfaceVariant),
                        _tag(post.type, colors.secondary),
                        _tag(post.deal, colors.primary),
                        if (post.video) _tag('Video listing', colors.primary),
                      ],
                    ),
                    if (_isMine && !post.isRemoved && _unavailable)
                      _ownerNotice(colors),
                    const SizedBox(height: 15),
                    Text(
                      _price,
                      style: TextStyle(
                        color: plotPostTextAccent(context, colors.secondary),
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.6,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      post.title,
                      style: TextStyle(
                        color: colors.onSurface,
                        fontSize: 21,
                        height: 1.25,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.45,
                      ),
                    ),
                    const SizedBox(height: 11),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          color: colors.onSurfaceVariant,
                          size: 19,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            _location,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 13,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 25),
                    _sectionTitle('Property overview'),
                    const SizedBox(height: 12),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 3.2,
                      children: [
                        for (final spec in specs)
                          _specification(spec.$1, spec.$2, spec.$3),
                      ],
                    ),
                    const SizedBox(height: 27),
                    _sectionTitle('About this property'),
                    const SizedBox(height: 10),
                    Text(
                      description,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.65,
                      ),
                    ),
                    const SizedBox(height: 27),
                    _sectionTitle('Seller information'),
                    const SizedBox(height: 12),
                    _sellerCard(),
                    if (_hasSocialLink) ...[
                      const SizedBox(height: 27),
                      _sectionTitle('Original ${post.platform} post'),
                      const SizedBox(height: 6),
                      Text(
                        post.socialUrl.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: _openSocialLink,
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 18,
                              ),
                              label: Text('Open on ${post.platform}'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          IconButton.outlined(
                            tooltip: 'Copy link',
                            onPressed: () => _copy(
                              post.socialUrl.trim(),
                              'Original post link copied.',
                            ),
                            icon: const Icon(Icons.copy_rounded, size: 18),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(top: BorderSide(color: colors.outlineVariant)),
            ),
            child: Row(
              children: [
                if (_hasPhone || _post.phoneNeedsLogin) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      // Guests log in first, then the call starts.
                      onPressed: _hasPhone
                          ? _callSeller
                          : () => _unlockPhone(thenCall: true),
                      icon: const Icon(Icons.call_outlined, size: 19),
                      label: const Text('Call'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    // Sold, rented and expired listings take no new inquiries.
                    onPressed: _unavailable ? null : widget.onShowInterest,
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 19,
                    ),
                    label: Text(
                      _unavailable ? 'No longer available' : 'Show interest',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: colors.onPrimary,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens [post]'s details page from any screen (notifications, chats,
/// inquiries), with the real saved state and Show Interest.
Future<void> openPostDetails(
  BuildContext context,
  PropertyPost post, {
  String fallbackLocation = '',
}) {
  final store = SavedPostsStore.instance;
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ValueListenableBuilder<Set<String>>(
        valueListenable: store.keys,
        builder: (pageContext, keys, _) => PropertyDetailsScreen(
          post: post,
          isSaved: keys.contains(post.storageKey),
          fallbackLocation: fallbackLocation,
          onToggleSaved: () async {
            final error = await store.toggle(post);
            if (error != null && pageContext.mounted) {
              ScaffoldMessenger.of(pageContext)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(error)));
            }
          },
          onShowInterest: () => openShowInterest(pageContext, post),
        ),
      ),
    ),
  );
}

/// Lists only carry a short copy of a post, so this fetches the full post
/// (GET /api/posts/:id) before opening it. Shows the error if it's gone.
Future<void> openPostById(
  BuildContext context,
  String postId, {
  String fallbackLocation = '',
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  PropertyPost? post;
  String? error;
  try {
    post = await ApiService.getPost(postId);
  } catch (e) {
    error = e.toString().replaceFirst('Exception: ', '');
  }
  navigator.pop(); // the loading circle
  if (!context.mounted) return;
  if (post == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(error ?? 'This post is no longer available.')),
      );
    return;
  }
  await openPostDetails(context, post, fallbackLocation: fallbackLocation);
}
