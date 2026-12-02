import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/property_post.dart';
import '../screens/seller_profile_screen.dart';
import '../services/api_service.dart';
import '../services/feed_videos.dart';
import '../screens/show_interest_screen.dart';
import '../theme/app_colors.dart';
import '../theme/property_icon_helper.dart';
import '../utils/image_urls.dart';
import '../utils/listing_format.dart';
import '../utils/video_links.dart';
import 'plotpost_gradient_button.dart';
import 'property_image.dart';
import 'comments_modal_sheet.dart';
import 'embed_player.dart';
import 'feed_video.dart';
import 'heart_burst.dart';
import 'login_prompt.dart';
import 'safety_actions.dart';
import 'report_post_modal.dart';
import 'share_post_modal_sheet.dart';

/// One heart burst on the photo: [at] is where the double-tap was.
class _Burst {
  const _Burst(this.id, this.at);
  final int id;
  final Offset? at;
}

class PropertyPostCard extends StatefulWidget {
  const PropertyPostCard({
    super.key,
    required this.post,
    required this.onTap,
    this.isSaved = false,
    this.onToggleSaved,
  });

  final PropertyPost post;
  final VoidCallback onTap;
  final bool isSaved;
  final VoidCallback? onToggleSaved;

  @override
  State<PropertyPostCard> createState() => _PropertyPostCardState();
}

class _PropertyPostCardState extends State<PropertyPostCard> {
  late bool _isLiked = widget.post.isLiked;
  late int _likeCount = widget.post.likesCount;

  // Hearts bursting where the photo was double-tapped (one per double-tap).
  final List<_Burst> _bursts = [];
  int _burstSeq = 0;
  Offset? _doubleTapAt;

  // Goes up each time the post is liked, so the heart button bounces.
  int _likePulse = 0;

  // Swiping through the photos.
  final PageController _photoPager = PageController();
  int _photoIndex = 0;

  // Your own listings get no "contact the seller" button. The account id is
  // remembered between cards so the button doesn't flicker.
  static String? _lastMyId;
  String? _myId = _lastMyId;

  @override
  void initState() {
    super.initState();
    ApiService.currentUserId().then((id) {
      _lastMyId = id;
      if (mounted && id != _myId) setState(() => _myId = id);
    });
  }

  bool get _isMine =>
      _myId != null && _myId!.isNotEmpty && _myId == widget.post.sellerUserId;

  @override
  void didUpdateWidget(covariant PropertyPostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post != widget.post) {
      _isLiked = widget.post.isLiked;
      _likeCount = widget.post.likesCount;
    }
    // A different post in this card: start again at its first photo.
    if (oldWidget.post.storageKey != widget.post.storageKey &&
        _photoIndex != 0) {
      _photoIndex = 0;
      if (_photoPager.hasClients) _photoPager.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    _photoPager.dispose();
    super.dispose();
  }

  bool get _hasSeller => (widget.post.sellerUserId ?? '').isNotEmpty;

  void _openSeller() {
    final id = widget.post.sellerUserId;
    if (id == null || id.isEmpty) return;
    openSellerProfile(context, userId: id, name: widget.post.seller);
  }

  Future<void> _toggleLike() async {
    final postId = widget.post.id;
    if (postId == null) return;
    // Likes are saved on the account, so guests log in first.
    final loggedIn = await ensureLoggedIn(
      context,
      title: 'Log in to like posts',
      message: 'Likes are saved on your PlotPost account.',
    );
    if (!loggedIn || !mounted) return;

    final wasLiked = _isLiked;
    final wasCount = _likeCount;
    final nextLiked = !wasLiked;
    setState(() {
      _isLiked = nextLiked;
      _likeCount = nextLiked ? wasCount + 1 : (wasCount > 0 ? wasCount - 1 : 0);
      if (nextLiked) _likePulse++;
    });

    final res = await ApiService.setPostLiked(postId, nextLiked);
    if (!mounted) return;
    if (res['success'] == true) {
      final count = res['likesCount'];
      if (count is num) setState(() => _likeCount = count.toInt());
      return;
    }
    // Not saved: put the heart back as it was.
    setState(() {
      _isLiked = wasLiked;
      _likeCount = wasCount;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Could not like the post.',
          ),
        ),
      );
  }

  // Double-tap likes the post (it never unlikes) and bursts a heart where
  // the finger was. Each double-tap gets its own heart.
  void _onDoubleTapPhoto() {
    if (!_isLiked) _toggleLike();
    HapticFeedback.lightImpact();
    final id = ++_burstSeq;
    setState(() => _bursts.add(_Burst(id, _doubleTapAt)));
  }

  void _removeBurst(int id) {
    if (mounted) setState(() => _bursts.removeWhere((b) => b.id == id));
  }

  String? get _displayImage => listingPhoto(widget.post);

  bool get _isVideo => isVideoPost(widget.post);

  void _showPostOptionsMenu(BuildContext context) {
    final theme = Theme.of(context);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (modalContext) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.4,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.copy_rounded, size: 20),
                title: const Text(
                  'Copy property details',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                onTap: () {
                  Navigator.pop(modalContext);
                  final lines = [
                    widget.post.title,
                    'Price: ${widget.post.price.isEmpty ? 'Price on request' : widget.post.price}',
                    'Type: ${widget.post.type} · ${widget.post.deal}',
                    if (widget.post.location.isNotEmpty)
                      'Location: ${widget.post.location}',
                  ];
                  Clipboard.setData(ClipboardData(text: lines.join('\n')));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Listing details copied to clipboard.'),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.flag_outlined,
                  color: Color(0xFFED4956),
                  size: 20,
                ),
                title: const Text(
                  'Report this post',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: Color(0xFFED4956),
                  ),
                ),
                subtitle: const Text(
                  'Flag fake, spam, or inappropriate content',
                  style: TextStyle(fontSize: 11),
                ),
                onTap: () {
                  Navigator.pop(modalContext);
                  showReportPostModal(context, widget.post);
                },
              ),
              if (_hasSeller)
                ListTile(
                  leading: const Icon(Icons.person_outline_rounded, size: 20),
                  title: const Text(
                    'View seller profile',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(modalContext);
                    _openSeller();
                  },
                ),
              if ((widget.post.sellerUserId ?? '').isNotEmpty)
                ListTile(
                  leading: const Icon(
                    Icons.block_rounded,
                    color: Color(0xFFED4956),
                    size: 20,
                  ),
                  title: const Text(
                    'Block this seller',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: Color(0xFFED4956),
                    ),
                  ),
                  subtitle: const Text(
                    'Hide their posts and stop their messages',
                    style: TextStyle(fontSize: 11),
                  ),
                  onTap: () {
                    Navigator.pop(modalContext);
                    blockPerson(
                      context,
                      userId: widget.post.sellerUserId!,
                      name: widget.post.seller,
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- contact

  bool get _unavailable =>
      widget.post.isSold || widget.post.isRented || widget.post.isExpired;

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Digits for tel: and WhatsApp. A 10-digit Indian number gets 91 in front
  /// for WhatsApp; a leading 0 is dropped.
  String get _phoneDigits =>
      widget.post.sellerPhone.replaceAll(RegExp(r'[^0-9]'), '');

  String get _whatsAppNumber {
    var digits = _phoneDigits;
    if (digits.length == 11 && digits.startsWith('0'))
      digits = digits.substring(1);
    if (digits.length == 10) digits = '91$digits';
    return digits;
  }

  void _countContact(String action) {
    final id = widget.post.id;
    if (id != null) ApiService.recordContact(id, action);
  }

  Future<void> _call() async {
    final number = widget.post.sellerPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (number.isEmpty) return;
    _countContact('call');
    try {
      final opened = await launchUrl(Uri(scheme: 'tel', path: number));
      if (!opened) _snack('Could not open the phone app.');
    } catch (_) {
      _snack('Could not open the phone app.');
    }
  }

  Future<void> _whatsApp() async {
    final number = _whatsAppNumber;
    if (number.isEmpty) return;
    _countContact('call');
    final title = widget.post.title.trim();
    final text = title.isEmpty
        ? 'Hi, I saw your listing on PlotPost.'
        : 'Hi, I saw your listing on PlotPost: $title';
    final uri = Uri.parse(
      'https://wa.me/$number?text=${Uri.encodeComponent(text)}',
    );
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) _snack('Could not open WhatsApp.');
    } catch (_) {
      _snack('Could not open WhatsApp.');
    }
  }

  /// Guests see "Log in to contact"; after logging in the feed reloads with
  /// the seller's number.
  Future<void> _logInToContact() async {
    await ensureLoggedIn(
      context,
      title: 'Log in to contact the seller',
      message: "Sellers' phone numbers are shown to people with a PlotPost account. It only takes a minute.",
    );
  }

  /// The original post or video opens in its own app (Instagram, YouTube,
  /// Facebook). Without a usable link, the post's page opens instead.
  Future<void> _openOriginal() async {
    final uri = Uri.tryParse(widget.post.socialUrl.trim());
    if (uri == null || !uri.hasScheme) {
      widget.onTap();
      return;
    }
    _countContact('link');
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) widget.onTap();
    } catch (_) {
      widget.onTap();
    }
  }

  // ---------------------------------------------------------------- build

  /// Where the post came from, for the seller line: "From Instagram",
  /// "On PlotPost" or "From a link".
  String get _source {
    final platform = widget.post.platform;
    if (const ['Instagram', 'Facebook', 'YouTube'].contains(platform))
      return 'From $platform';
    if (platform == 'PlotPost' || widget.post.socialUrl.trim().isEmpty)
      return 'On PlotPost';
    final site =
        embedFor(widget.post)?.siteName ?? linkSiteName(widget.post.socialUrl);
    if (site != null) return 'From $site';
    return 'From a link';
  }

  /// The post has a link to the original (Instagram, Facebook, YouTube...).
  bool get _hasOriginal {
    final uri = Uri.tryParse(widget.post.socialUrl.trim());
    return uri != null && uri.hasScheme && uri.host.isNotEmpty;
  }

  /// A video the card plays itself (uploaded to PlotPost, or a link to a
  /// video file). Null for photos and for YouTube/Instagram/Facebook links.
  String? get _playable => playableVideoUrl(widget.post);

  /// The photos to swipe through: every uploaded photo (up to 8), or the
  /// link's picture. A video link shows one picture with the play button.
  /// With a playable video, the video comes first and the post's own photos
  /// follow (a link post's picture is only the video's thumbnail: left out).
  List<String> get _photos {
    final post = widget.post;
    if (_playable != null) {
      return post.socialUrl.trim().isEmpty
          ? post.imagePaths.take(7).toList()
          : const [];
    }
    if (!_isVideo && post.imagePaths.length > 1)
      return post.imagePaths.take(8).toList();
    final one = _displayImage;
    return one == null ? const [] : [one];
  }

  // Instagram-style card: seller header, the photos / video edge to edge with
  // nothing written on them, the action row (like, comment, share ... save),
  // likes, the caption, price and details, contact, comments and time.
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final post = widget.post;
    final muted = colors.onSurfaceVariant;
    final accent = plotPostTextAccent(context, colors.primary);

    final photos = _photos;
    final playable = _playable;
    // The pages to swipe: the video (if the card plays one), then photos.
    final videoPages = playable == null ? 0 : 1;
    final pageCount = videoPages + photos.length;
    final photoIndex = _photoIndex < pageCount ? _photoIndex : 0;
    final onVideoPage = playable != null && photoIndex == 0;
    // YouTube, Facebook and Instagram posts play in the site's own player.
    // Nothing is drawn on top of it (their rules); this card has nothing on
    // its media anyway.
    final embed = playable == null ? embedFor(post) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(colors, muted),
        if (embed != null)
          EmbedPlayer(
            embed: embed,
            cover: _displayImage,
            fallback: _photoFallback(post),
            onOpenOriginal: _openOriginal,
          )
        else
          _media(
            post,
            photos: photos,
            playable: playable,
            videoPages: videoPages,
            pageCount: pageCount,
            photoIndex: photoIndex,
            onVideoPage: onVideoPage,
          ),
        _actionRow(colors, pageCount: embed == null ? pageCount : 0, photoIndex: photoIndex),
        _details(colors, muted: muted, accent: accent),
      ],
    );
  }

  /// Ring avatar, seller name and place; the ⋯ menu on the right.
  Widget _header(ColorScheme colors, Color muted) {
    final post = widget.post;
    final place = titleCasePlace(post.location);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: _hasSeller ? _openSeller : null,
                borderRadius: BorderRadius.circular(24),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Gradient ring, like a story ring.
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: plotPostPrimaryGradient,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Theme.of(context).scaffoldBackgroundColor,
                          ),
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: colors.primary.withValues(
                              alpha: 0.14,
                            ),
                            child: Text(
                              post.initials,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              post.seller,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                              ),
                            ),
                            if (place.isNotEmpty)
                              Text(
                                place,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.25,
                                  color: colors.onSurface,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: () => _showPostOptionsMenu(context),
            tooltip: 'Post options',
            icon: Icon(Icons.more_horiz_rounded, color: colors.onSurface),
          ),
        ],
      ),
    );
  }

  /// The photos (swipe) or the card's own video, 4:5, edge to edge. Only a
  /// Sold / Rented / Expired tag, the photo counter and the sound button sit
  /// on it.
  Widget _media(
    PropertyPost post, {
    required List<String> photos,
    required String? playable,
    required int videoPages,
    required int pageCount,
    required int photoIndex,
    required bool onVideoPage,
  }) {
    Widget photoAt(String path) => PropertyImage(
      path: path,
      fit: BoxFit.cover,
      cacheWidth: 1080,
      errorBuilder: (_, _, _) => _photoFallback(post),
    );

    // The card's own video: plays silently while it's the video most on
    // screen (see FeedVideos); taps open the details.
    Widget videoPage() => Semantics(
      label: 'Video. Tap to see the property.',
      child: FeedVideo(
        url: playable!,
        poster: post.videoPoster.isNotEmpty ? post.videoPoster : _displayImage,
        fallback: _photoFallback(post),
      ),
    );
    Widget pageAt(int index) =>
        index < videoPages ? videoPage() : photoAt(photos[index - videoPages]);

    final Widget area;
    if (pageCount == 0) {
      area = _photoFallback(post);
    } else if (pageCount == 1) {
      area = pageAt(0);
    } else {
      area = Semantics(
        label: onVideoPage
            ? 'Video, then ${plural(photos.length, 'photo', 'photos')}. Swipe for more.'
            : 'Photo ${photoIndex + 1 - videoPages} of ${photos.length}. Swipe for more.',
        child: PageView.builder(
          controller: _photoPager,
          itemCount: pageCount,
          onPageChanged: (index) => setState(() => _photoIndex = index),
          itemBuilder: (_, index) => pageAt(index),
        ),
      );
    }

    final status = post.isSold
        ? 'Sold'
        : post.isRented
        ? 'Rented'
        : post.isExpired
        ? 'Expired'
        : '';

    return AspectRatio(
      aspectRatio: 4 / 5,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              // A video link from a site PlotPost can't play opens in its app.
              onTap: _isVideo && playable == null ? _openOriginal : widget.onTap,
              onDoubleTapDown: (details) => _doubleTapAt = details.localPosition,
              onDoubleTap: _onDoubleTapPhoto,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(child: area),
                  if (_isVideo && playable == null)
                    IgnorePointer(
                      child: Semantics(
                        label: 'Video. Tap to play it in its app.',
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 38,
                          ),
                        ),
                      ),
                    ),
                  // Hearts burst where the photo was double-tapped (or in
                  // the middle, if the spot isn't known).
                  for (final burst in _bursts)
                    Positioned.fill(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          const size = 96.0;
                          final half = HeartBurst.extent(size) / 2;
                          final at = burst.at ??
                              Offset(box.maxWidth / 2, box.maxHeight / 2);
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                left: at.dx - half,
                                top: at.dy - half,
                                child: HeartBurst(
                                  key: ValueKey(burst.id),
                                  size: size,
                                  onDone: () => _removeBurst(burst.id),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (status.isNotEmpty)
            Positioned(
              left: 12,
              top: 12,
              child: IgnorePointer(
                child: _photoBadge(
                  status,
                  background: post.isSold
                      ? const Color(0xFFB91C1C)
                      : const Color(0xFF404040),
                  foreground: Colors.white,
                ),
              ),
            ),
          // "2/5", like Instagram's counter.
          if (pageCount > 1)
            Positioned(
              right: 12,
              top: 12,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${photoIndex + 1}/$pageCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          // Sound on / off for feed videos (one setting for all of them),
          // only while the video is the page showing.
          if (onVideoPage)
            Positioned(
              right: 12,
              bottom: 12,
              child: ListenableBuilder(
                listenable: FeedVideos.instance,
                builder: (context, _) {
                  final isMuted = FeedVideos.instance.muted;
                  return IconButton(
                    onPressed: () => FeedVideos.instance.setMuted(!isMuted),
                    tooltip: isMuted ? 'Turn sound on' : 'Turn sound off',
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.5),
                      minimumSize: const Size(40, 40),
                    ),
                    icon: Icon(
                      isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  /// Like, comment, share on the left, the photo dots in the middle, save on
  /// the right.
  Widget _actionRow(
    ColorScheme colors, {
    required int pageCount,
    required int photoIndex,
  }) {
    final post = widget.post;
    Widget action({
      required String semantics,
      required VoidCallback onPressed,
      required Widget icon,
    }) => IconButton(
      onPressed: onPressed,
      tooltip: semantics,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      icon: icon,
    );

    return SizedBox(
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (pageCount > 1)
            ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < pageCount; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == photoIndex
                            ? colors.primary
                            : colors.onSurfaceVariant.withValues(alpha: 0.35),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                action(
                  semantics: _isLiked ? 'Unlike' : 'Like',
                  onPressed: _toggleLike,
                  // Bounces each time the post is liked (not when the card
                  // first shows).
                  icon: TweenAnimationBuilder<double>(
                    key: ValueKey(_likePulse),
                    tween: Tween(begin: _likePulse == 0 ? 1.0 : 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 450),
                    builder: (context, t, child) => Transform.scale(
                      scale: 1 + 0.35 * math.sin(math.pi * t) * (1 - t * 0.4),
                      child: child,
                    ),
                    child: Icon(
                      _isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 26,
                      color: _isLiked
                          ? const Color(0xFFEF4444)
                          : colors.onSurface,
                    ),
                  ),
                ),
                action(
                  semantics: 'Comments',
                  onPressed: () => showCommentsModalSheet(context, post),
                  icon: PropertyIconHelper.commentImageAsset(
                    size: 23,
                    color: colors.onSurface,
                  ),
                ),
                action(
                  semantics: 'Share',
                  onPressed: () {
                    _countContact('share');
                    showSharePostModalSheet(context, post);
                  },
                  icon: PropertyIconHelper.shareImageAsset(
                    size: 21,
                    color: colors.onSurface,
                  ),
                ),
                const Spacer(),
                if (widget.onToggleSaved != null)
                  action(
                    semantics: widget.isSaved ? 'Remove from saved' : 'Save',
                    onPressed: widget.onToggleSaved!,
                    icon: Icon(
                      widget.isSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 26,
                      color: widget.isSaved
                          ? const Color(0xFFFFB000)
                          : colors.onSurface,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Likes, "seller caption", price and details, contact, comments, time.
  Widget _details(
    ColorScheme colors, {
    required Color muted,
    required Color accent,
  }) {
    final post = widget.post;
    final price = formatPrice(post.price, post.deal);
    final facts = [
      if (post.type.trim().isNotEmpty) post.type.trim(),
      if (isRental(post.deal)) 'For rent',
      if (bedroomsLabel(post.bedrooms).isNotEmpty) bedroomsLabel(post.bedrooms),
      if (post.area.trim().isNotEmpty) post.area.trim(),
    ].join(' · ');
    final caption = post.title.trim().isNotEmpty
        ? post.title.trim()
        : post.description.trim();
    final age = shortAge(post.age);
    final footer = [
      if (age.isNotEmpty) age,
      _source,
    ].join(' · ').toUpperCase();

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Price first: it's what people scan for.
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: GestureDetector(
                  onTap: widget.onTap,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: price.main),
                        if (price.suffix.isNotEmpty)
                          TextSpan(
                            text: price.suffix,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: colors.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              if (post.isNew && !_unavailable) ...[
                const SizedBox(width: 8),
                _photoBadge('New'),
              ],
            ],
          ),
          if (facts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                facts,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: muted, height: 1.3),
              ),
            ),
          if (caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: GestureDetector(
                onTap: widget.onTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      post.seller,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      caption,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.3,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (!_isMine) ...[const SizedBox(height: 12), _contactRow(colors)],
          if (post.commentsCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: GestureDetector(
                onTap: () => showCommentsModalSheet(context, post),
                child: Text(
                  post.commentsCount == 1
                      ? 'View 1 comment'
                      : 'View all ${post.commentsCount} comments',
                  style: TextStyle(fontSize: 13, color: muted),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    footer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 0.3,
                      color: muted,
                    ),
                  ),
                ),
                const Spacer(),
                if (_hasOriginal) ...[
                  InkWell(
                    onTap: _openOriginal,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'ORIGINAL POST',
                            style: TextStyle(
                              fontSize: 10.5,
                              letterSpacing: 0.3,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(Icons.north_east_rounded, size: 12, color: accent),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                InkWell(
                  onTap: widget.onTap,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'VIEW DETAILS',
                          style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 0.3,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(Icons.chevron_right_rounded, size: 14, color: accent),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// No picture: the property type's icon, and for a link from a site like
  /// OLX (which doesn't share its photos) the site's name under it.
  Widget _photoFallback(PropertyPost post) {
    final url = post.socialUrl.toLowerCase();
    final platform = post.platform.toLowerCase();
    final isInstagram = platform.contains('instagram') || url.contains('instagram.com');
    final isFacebook = platform.contains('facebook') || url.contains('facebook.com');
    final isYoutube = platform.contains('youtube') || url.contains('youtube.com') || url.contains('youtu.be');

    final site = linkSiteName(post.socialUrl) ?? (isInstagram ? 'Instagram' : isFacebook ? 'Facebook' : isYoutube ? 'YouTube' : null);

    return Container(
      decoration: BoxDecoration(
        gradient: isInstagram
            ? const LinearGradient(
                colors: [Color(0xFF833AB4), Color(0xFFFD1D1D), Color(0xFFFCB045)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : isFacebook
            ? const LinearGradient(
                colors: [Color(0xFF1877F2), Color(0xFF0056B3)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : isYoutube
            ? const LinearGradient(
                colors: [Color(0xFFE62117), Color(0xFF990000)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: (isInstagram || isFacebook || isYoutube) ? null : post.color,
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isInstagram
                ? Icons.camera_alt_rounded
                : isFacebook
                ? Icons.facebook_rounded
                : isYoutube
                ? Icons.play_circle_fill_rounded
                : PropertyIconHelper.getPropertyTypeIcon(post.type),
            size: 52,
            color: Colors.white,
          ),
          if (site != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Video Post on $site',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// A pill on the photo. No [background] = the orange gradient.
  Widget _photoBadge(String text, {Color? background, Color? foreground}) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        gradient: background == null ? plotPostPrimaryGradient : null,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: foreground ?? plotPostOnAccent,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  /// One main button, by what the seller gave: WhatsApp (plus a Call
  /// button), "Log in to contact" for guests, or Enquire.
  Widget _contactRow(ColorScheme colors) {
    final post = widget.post;
    if (_unavailable) {
      return SizedBox(
        width: double.infinity,
        height: 46,
        child: OutlinedButton(
          onPressed: null,
          child: const Text('No longer available'),
        ),
      );
    }
    Widget label(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 19, color: plotPostOnAccent),
        const SizedBox(width: 8),
        Text(text),
      ],
    );
    if (_phoneDigits.isNotEmpty) {
      return Row(
        children: [
          Expanded(
            child: Semantics(
              label: 'WhatsApp the seller',
              button: true,
              excludeSemantics: true,
              onTap: _whatsApp,
              child: PlotPostGradientButton(
                height: 46,
                borderRadius: 12,
                onPressed: _whatsApp,
                child: label(Icons.chat_rounded, 'WhatsApp'),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 46,
              child: Semantics(
                label: 'Call the seller',
                button: true,
                excludeSemantics: true,
                onTap: _call,
                child: OutlinedButton.icon(
                  onPressed: _call,
                  icon: const Icon(Icons.call_outlined, size: 19),
                  label: const Text('Call'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.onSurface,
                    side: BorderSide(color: colors.outline),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (post.phoneNeedsLogin) {
      return PlotPostGradientButton(
        height: 46,
        borderRadius: 12,
        onPressed: _logInToContact,
        child: label(Icons.lock_open_rounded, 'Log in to contact'),
      );
    }
    return PlotPostGradientButton(
      height: 46,
      borderRadius: 12,
      onPressed: () => openShowInterest(context, post),
      child: label(Icons.mail_outline_rounded, 'Enquire'),
    );
  }
}
