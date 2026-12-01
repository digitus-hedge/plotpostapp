import 'package:flutter/material.dart';

import '../models/property_post.dart';
import '../theme/app_colors.dart';
import '../theme/property_icon_helper.dart';
import '../utils/image_urls.dart';
import '../utils/listing_format.dart';
import 'property_image.dart';

/// A small listing for the two-column Explore grid: photo, price, and
/// "Type · Area". Tap opens the listing; the bookmark saves it.
class ExploreTile extends StatelessWidget {
  const ExploreTile({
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final price = formatPrice(post.price, post.deal);
    final place = titleCasePlace(post.shortLocation);
    final line = [
      if (post.type.trim().isNotEmpty) post.type.trim(),
      if (place.isNotEmpty) place,
    ].join(' · ');
    final photo = listingPhoto(post);
    final video = isVideoPost(post);
    final badge = post.isSold
        ? 'Sold'
        : post.isRented
        ? 'Rented'
        : post.isExpired
        ? 'Expired'
        : isRental(post.deal)
        ? 'For rent'
        : '';

    return Semantics(
      button: true,
      label: [
        '${price.main}${price.suffix}',
        if (line.isNotEmpty) line,
        if (badge.isNotEmpty && badge != 'For rent') badge,
      ].join(', '),
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 4 / 5,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ExcludeSemantics(
                      child: photo != null
                          ? PropertyImage(
                              path: photo,
                              fit: BoxFit.cover,
                              cacheWidth: 500,
                              errorBuilder: (_, _, _) => _fallback(),
                            )
                          : _fallback(),
                    ),
                    if (badge.isNotEmpty)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: ExcludeSemantics(child: _badge(badge)),
                      ),
                    if (video)
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: ExcludeSemantics(
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    if (onToggleSaved != null)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: IconButton(
                          onPressed: onToggleSaved,
                          tooltip: isSaved ? 'Remove from saved' : 'Save',
                          style: IconButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          icon: Container(
                            width: 32,
                            height: 32,
                            decoration: const BoxDecoration(
                              color: Color(0x8C000000),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isSaved
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              size: 18,
                              color: isSaved
                                  ? const Color(0xFFF59446)
                                  : Colors.white,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: price.main),
                    if (price.suffix.isNotEmpty)
                      TextSpan(
                        text: price.suffix,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: colors.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (line.isNotEmpty) ...[
              const SizedBox(height: 2),
              ExcludeSemantics(
                child: Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _fallback() {
    final url = post.socialUrl.toLowerCase();
    final platform = post.platform.toLowerCase();
    final isInstagram = platform.contains('instagram') || url.contains('instagram.com');
    final isFacebook = platform.contains('facebook') || url.contains('facebook.com');
    final isYoutube = platform.contains('youtube') || url.contains('youtube.com') || url.contains('youtu.be');

    final String label = isInstagram
        ? 'Instagram Reel'
        : isFacebook
        ? 'Facebook Video'
        : isYoutube
        ? 'YouTube Video'
        : post.type.trim().isNotEmpty
        ? post.type.trim()
        : 'Listing';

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
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isInstagram
                ? Icons.camera_alt_rounded
                : isFacebook
                ? Icons.facebook_rounded
                : isYoutube
                ? Icons.play_circle_fill_rounded
                : PropertyIconHelper.getPropertyTypeIcon(post.type),
            size: 38,
            color: Colors.white,
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Tap for details',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white70,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String text) {
    final rent = text == 'For rent';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: rent ? plotPostPrimaryGradient : null,
        color: rent
            ? null
            : text == 'Sold'
            ? const Color(0xFFB91C1C)
            : const Color(0xFF404040),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: rent ? plotPostOnAccent : Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
