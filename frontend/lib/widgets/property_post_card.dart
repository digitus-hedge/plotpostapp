import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/property_post.dart';
import '../screens/seller_profile_screen.dart';
import '../services/api_service.dart';
import '../screens/show_interest_screen.dart';
import '../theme/app_colors.dart';
import '../theme/property_icon_helper.dart';
import '../utils/image_urls.dart';
import '../utils/listing_format.dart';
import 'plotpost_gradient_button.dart';
import 'property_image.dart';
import 'comments_modal_sheet.dart';
import 'login_prompt.dart';
import 'safety_actions.dart';
import 'report_post_modal.dart';
import 'share_post_modal_sheet.dart';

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
  bool _showHeartOverlay = false;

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
    if (oldWidget.post.storageKey != widget.post.storageKey && _photoIndex != 0) {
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
          content: Text(res['message']?.toString() ?? 'Could not like the post.'),
        ),
      );
  }

  void _onDoubleTapPhoto() {
    if (!_isLiked) {
      _toggleLike();
    }

    setState(() => _showHeartOverlay = true);

    Future.delayed(const Duration(milliseconds: 750), () {
      if (mounted) {
        setState(() => _showHeartOverlay = false);
      }
    });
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
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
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
    if (digits.length == 11 && digits.startsWith('0')) digits = digits.substring(1);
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
    final uri = Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}');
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
      message:
          "Sellers' phone numbers are shown to people with a PlotPost account. It only takes a minute.",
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
    if (const ['Instagram', 'Facebook', 'YouTube'].contains(platform)) return 'From $platform';
    if (platform == 'PlotPost' || widget.post.socialUrl.trim().isEmpty) return 'On PlotPost';
    return 'From a link';
  }

  /// The post has a link to the original (Instagram, Facebook, YouTube...).
  bool get _hasOriginal {
    final uri = Uri.tryParse(widget.post.socialUrl.trim());
    return uri != null && uri.hasScheme && uri.host.isNotEmpty;
  }

  /// The photos to swipe through: every uploaded photo (up to 8), or the
  /// link's picture. A video shows one picture with the play button.
  List<String> get _photos {
    final post = widget.post;
    if (!_isVideo && post.imagePaths.length > 1) return post.imagePaths.take(8).toList();
    final one = _displayImage;
    return one == null ? const [] : [one];
  }

  // White text on the photo, with a soft shadow so it reads on bright skies.
  static const _onPhotoShadow = [Shadow(color: Color(0x73000000), blurRadius: 8)];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final post = widget.post;
    final hairline = dark ? const Color(0x14FFFFFF) : colors.outline;
    final muted = colors.onSurfaceVariant;

    final age = shortAge(post.age);
    final subline = [_source, if (age.isNotEmpty) age].join(' · ');
    final price = formatPrice(post.price, post.deal);
    // Under the price: "3 BHK · 10 cents · Chevayur, Kozhikode".
    final details = [
      if (bedroomsLabel(post.bedrooms).isNotEmpty) bedroomsLabel(post.bedrooms),
      if (post.area.trim().isNotEmpty) post.area.trim(),
      if (titleCasePlace(post.location).isNotEmpty) titleCasePlace(post.location),
    ].join(' · ');
    final photos = _photos;
    final photoIndex = _photoIndex < photos.length ? _photoIndex : 0;

    Widget photoAt(String path) => PropertyImage(
          path: path,
          fit: BoxFit.cover,
          cacheWidth: 1080,
          errorBuilder: (_, _, _) => _photoFallback(post),
        );

    final Widget photoArea;
    if (photos.isEmpty) {
      photoArea = _photoFallback(post);
    } else if (photos.length == 1) {
      photoArea = photoAt(photos.first);
    } else {
      // Swipe left and right through the photos; the dots follow.
      photoArea = Semantics(
        label: 'Photo ${photoIndex + 1} of ${photos.length}. Swipe for more.',
        child: PageView.builder(
          controller: _photoPager,
          itemCount: photos.length,
          onPageChanged: (index) => setState(() => _photoIndex = index),
          itemBuilder: (_, index) => photoAt(photos[index]),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The photo, edge to edge (4:5). Seller on top, price at the bottom.
        AspectRatio(
          aspectRatio: 4 / 5,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  onTap: _isVideo ? _openOriginal : widget.onTap,
                  onDoubleTap: _onDoubleTapPhoto,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(child: photoArea),
                      // Shades and text ignore touches, so swiping works anywhere.
                      const Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 120,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x99000000), Color(0x00000000)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 210,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x00000000), Color(0xCC000000)],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (_isVideo)
                        IgnorePointer(
                          child: Semantics(
                            label: 'Video. Tap to play it in its app.',
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                              child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 38),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 16,
                        child: IgnorePointer(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Sold / Rented / Expired, or the type, For rent and New.
                              Row(
                                children: [
                                  if (post.isSold || post.isRented || post.isExpired)
                                    _photoBadge(
                                      post.isSold ? 'Sold' : post.isRented ? 'Rented' : 'Expired',
                                      background: post.isSold ? const Color(0xFFB91C1C) : const Color(0xFF404040),
                                      foreground: Colors.white,
                                    )
                                  else ...[
                                    if (post.type.trim().isNotEmpty) ...[
                                      _photoBadge(
                                        post.type.trim(),
                                        background: const Color(0x2EFFFFFF),
                                        foreground: Colors.white,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    if (isRental(post.deal)) ...[
                                      _photoBadge(
                                        'For rent',
                                        background: const Color(0x2EFFFFFF),
                                        foreground: Colors.white,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    if (post.isNew) _photoBadge('New'),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(text: price.main),
                                    if (price.suffix.isNotEmpty)
                                      TextSpan(
                                        text: price.suffix,
                                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: 0),
                                      ),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.7,
                                  height: 1.1,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                  shadows: _onPhotoShadow,
                                ),
                              ),
                              if (details.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    details,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xFFEDEDED),
                                      fontSize: 14.5,
                                      height: 1.3,
                                      shadows: _onPhotoShadow,
                                    ),
                                  ),
                                ),
                              if (photos.length > 1)
                                Padding(
                                  padding: const EdgeInsets.only(top: 14),
                                  child: ExcludeSemantics(
                                    child: Row(
                                      children: [
                                        for (var i = 0; i < photos.length; i++)
                                          AnimatedContainer(
                                            duration: const Duration(milliseconds: 180),
                                            margin: const EdgeInsets.only(right: 5),
                                            width: i == photoIndex ? 18 : 6,
                                            height: 4,
                                            decoration: BoxDecoration(
                                              color: i == photoIndex ? Colors.white : const Color(0x73FFFFFF),
                                              borderRadius: BorderRadius.circular(2),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (_showHeartOverlay)
                        IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: const BoxDecoration(color: Colors.black38, shape: BoxShape.circle),
                            child: const Icon(Icons.favorite_rounded, color: Color(0xFFEF4444), size: 72),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // Seller, Save and options sit outside the photo's tap area, so
              // they answer at once. Only the name itself opens the profile.
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 6, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: InkWell(
                            onTap: _hasSeller ? _openSeller : null,
                            borderRadius: BorderRadius.circular(24),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(6, 4, 10, 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0x4DF07818),
                                      border: Border.all(color: const Color(0xFFFFB000), width: 1.5),
                                    ),
                                    child: Text(
                                      post.initials,
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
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
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w600,
                                            height: 1.3,
                                            color: Colors.white,
                                            shadows: _onPhotoShadow,
                                          ),
                                        ),
                                        Text(
                                          subline,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            height: 1.3,
                                            color: Color(0xFFE5E5E5),
                                            shadows: _onPhotoShadow,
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
                      if (widget.onToggleSaved != null)
                        IconButton(
                          onPressed: widget.onToggleSaved,
                          tooltip: widget.isSaved ? 'Remove from saved' : 'Save',
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black.withValues(alpha: 0.4),
                            minimumSize: const Size(44, 44),
                          ),
                          icon: Icon(
                            widget.isSaved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                            size: 22,
                            color: widget.isSaved ? const Color(0xFFFFB000) : Colors.white,
                          ),
                        ),
                      const SizedBox(width: 4),
                      IconButton(
                        onPressed: () => _showPostOptionsMenu(context),
                        tooltip: 'Post options',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.4),
                          minimumSize: const Size(44, 44),
                        ),
                        icon: const Icon(Icons.more_horiz_rounded, size: 22, color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Title and contact.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (post.title.trim().isNotEmpty)
                Text(
                  post.title.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.35),
                ),
              if (!_isMine) ...[
                const SizedBox(height: 14),
                _contactRow(colors),
              ],
            ],
          ),
        ),

        // Like, comment, share, and the original post.
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
          child: Row(
            children: [
              _socialButton(
                label: _likeCount > 0 ? '$_likeCount' : '',
                semantics: _isLiked
                    ? 'Unlike, ${plural(_likeCount, 'like', 'likes')}'
                    : 'Like, ${plural(_likeCount, 'like', 'likes')}',
                onPressed: _toggleLike,
                icon: Icon(
                  _isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  size: 21,
                  color: _isLiked ? const Color(0xFFEF4444) : colors.onSurface,
                ),
              ),
              _socialButton(
                label: post.commentsCount > 0 ? '${post.commentsCount}' : '',
                semantics: post.commentsCount > 0 ? 'Comments, ${post.commentsCount}' : 'Comment',
                onPressed: () => showCommentsModalSheet(context, post),
                icon: PropertyIconHelper.commentImageAsset(size: 20, color: colors.onSurface),
              ),
              _socialButton(
                label: '',
                semantics: 'Share',
                onPressed: () {
                  _countContact('share');
                  showSharePostModalSheet(context, post);
                },
                icon: PropertyIconHelper.shareImageAsset(size: 18, color: colors.onSurface),
              ),
              const Spacer(),
              if (_hasOriginal)
                Semantics(
                  button: true,
                  label: 'Open the original post',
                  onTap: _openOriginal,
                  excludeSemantics: true,
                  child: TextButton(
                    onPressed: _openOriginal,
                    style: TextButton.styleFrom(
                      foregroundColor: muted,
                      minimumSize: const Size(44, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Original post'),
                        SizedBox(width: 4),
                        Icon(Icons.north_east_rounded, size: 14),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),

        // A line between posts.
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 14),
          child: Divider(height: 1, thickness: 1, color: hairline),
        ),
      ],
    );
  }

  Widget _photoFallback(PropertyPost post) => Container(
        color: post.color,
        alignment: Alignment.center,
        child: Icon(
          _isVideo
              ? Icons.play_circle_fill_rounded
              : PropertyIconHelper.getPropertyTypeIcon(post.type),
          size: 52,
          color: Colors.white.withValues(alpha: 0.85),
        ),
      );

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
                    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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

  Widget _socialButton({
    required String label,
    required String semantics,
    required VoidCallback onPressed,
    required Widget icon,
  }) {
    final style = TextButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85),
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
    return Semantics(
      button: true,
      label: semantics,
      onTap: onPressed,
      excludeSemantics: true,
      // No number (0 likes, Share): just the icon.
      child: label.isEmpty
          ? TextButton(onPressed: onPressed, style: style, child: icon)
          : TextButton.icon(onPressed: onPressed, icon: icon, label: Text(label), style: style),
    );
  }
}
