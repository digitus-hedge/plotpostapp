import 'package:flutter/material.dart';

class PropertyPost {
  const PropertyPost({
    required this.platform,
    required this.seller,
    required this.age,
    required this.title,
    required this.type,
    required this.deal,
    this.video = false,
    this.height = 130,
    this.color = const Color(0xFF8A7650),
    this.price = '',
    this.location = '',
    this.description = '',
    this.socialUrl = '',
    this.imagePaths = const [],
    this.isUserPost = false,
    this.sellerPhone = '',
    this.area = '',
    this.bedrooms = '',
    this.bathrooms = '',
    this.likesCount = 0,
    this.commentsCount = 0,
    this.isLiked = false,
    this.sellerUserId,
    this.id,
    this.isRemoved = false,
    this.removedReason = '',
    this.hasPhone = false,
    this.phoneHidden = false,
    this.status = 'active',
    this.expiresAt,
    this.isExpired = false,
    this.createdAt,
    this.videoPublicId = '',
    this.videoUrl = '',
    this.videoPoster = '',
    this.videoDuration,
  });

  final String platform, seller, age, title, type, deal;
  final bool video;
  final double height;
  final Color color;
  final String price, location, description, socialUrl;
  final String sellerPhone, area, bedrooms, bathrooms;
  final int likesCount;
  final int commentsCount;
  final bool isLiked;
  final String? sellerUserId;
  final String? id;
  final List<String> imagePaths;
  final bool isUserPost;

  /// Removed by PlotPost (breaks the rules). Only the seller still sees it,
  /// in My Listings, with [removedReason].
  final bool isRemoved;
  final String removedReason;

  /// The seller shared a phone number. For people who aren't logged in the
  /// server leaves [sellerPhone] empty and sets [phoneHidden]: the app shows
  /// "Log in to see the number" instead. Numbers written in the text are
  /// hidden for them too.
  final bool hasPhone;
  final bool phoneHidden;

  /// active, sold or rented.
  final String status;

  bool get isSold => status == 'sold';
  bool get isRented => status == 'rented';

  /// Active listings show for 90 days, then leave the feed until the seller
  /// renews them in My Listings. Null for posts the server sent no date for.
  final DateTime? expiresAt;

  /// Active but past its 90 days (sent by the server).
  final bool isExpired;

  /// When it was posted. Null for posts the server sent no date for.
  final DateTime? createdAt;

  /// A video uploaded to PlotPost (not a link): its Cloudinary name, the MP4
  /// to play, its cover picture and its length in seconds. Empty (or null)
  /// when there's none.
  final String videoPublicId;
  final String videoUrl;
  final String videoPoster;
  final double? videoDuration;

  /// The post has its own video file that PlotPost can play.
  bool get hasUploadedVideo => videoUrl.isNotEmpty;

  /// Posted in the last 24 hours (the "New" label on cards).
  bool get isNew {
    final date = createdAt;
    return date != null && DateTime.now().difference(date).inHours < 24;
  }

  /// Shown in the feed: not removed, sold, rented or expired.
  bool get isLive => !isRemoved && !isSold && !isRented && !isExpired;

  /// Whole days until it expires (0 = today). Null when there's no date or
  /// it isn't active.
  int? get daysLeft {
    final date = expiresAt;
    if (date == null || isSold || isRented || isExpired) return null;
    final hours = date.difference(DateTime.now()).inHours;
    return hours <= 0 ? 0 : (hours / 24).ceil();
  }

  /// A phone number exists, but this viewer has to log in to see it.
  bool get phoneNeedsLogin =>
      sellerPhone.trim().isEmpty && hasPhone && phoneHidden;

  /// Reads a full post (feed, details, saved) or a short post summary (chats,
  /// inquiries, notifications send only _id, title, price, location, image).
  /// Accepts `_id` or `id`, and missing fields never crash.
  factory PropertyPost.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final imageUrls = json['imageUrls'] is List
        ? (json['imageUrls'] as List)
              .whereType<String>()
              .where((url) => url.isNotEmpty)
              .toList()
        : <String>[];
    for (final key in const ['imageUrl', 'image']) {
      final single = json[key];
      if (imageUrls.isEmpty && single is String && single.isNotEmpty) {
        imageUrls.add(single);
      }
    }

    return PropertyPost(
      id: idOf(json),
      platform: _text(json['platform'], 'PlotPost'),
      seller: _firstText([
        user['name'],
        json['sellerName'],
        json['seller'],
      ], 'PlotPost User'),
      age: _relativeAge(json['createdAt']?.toString()),
      title: _firstText([json['title'], json['caption']], ''),
      type: _text(json['type'], 'Plot'),
      deal: _text(json['deal'], 'For sale'),
      video: json['video'] == true,
      price: _text(json['price'], ''),
      location: _text(json['location'], ''),
      description: _text(json['description'], ''),
      socialUrl: _text(json['socialUrl'], ''),
      imagePaths: imageUrls,
      isUserPost: true,
      sellerPhone: _text(json['sellerPhone'], ''),
      area: _text(json['area'], ''),
      bedrooms: _text(json['bedrooms'], ''),
      bathrooms: _text(json['bathrooms'], ''),
      likesCount: json['likesCount'] is num
          ? (json['likesCount'] as num).toInt()
          : ((json['likes'] is List) ? (json['likes'] as List).length : 0),
      commentsCount: json['commentsCount'] is num
          ? (json['commentsCount'] as num).toInt()
          : ((json['comments'] is List)
                ? (json['comments'] as List).length
                : 0),
      isLiked: json['isLiked'] == true,
      sellerUserId:
          idOf(user) ??
          (json['user'] is String ? json['user'] as String : null),
      isRemoved: (json['removedAt']?.toString() ?? '').isNotEmpty,
      removedReason: _text(json['removedReason'], ''),
      hasPhone:
          json['hasPhone'] == true ||
          (json['sellerPhone']?.toString().trim() ?? '').isNotEmpty,
      phoneHidden: json['phoneHidden'] == true,
      status: _text(json['status'], 'active'),
      expiresAt: DateTime.tryParse(json['expiresAt']?.toString() ?? '')
          ?.toLocal(),
      isExpired: json['isExpired'] == true,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '')
          ?.toLocal(),
      videoPublicId: json['videoPublicId']?.toString() ?? '',
      videoUrl: json['videoUrl']?.toString() ?? '',
      videoPoster: json['videoPoster']?.toString() ?? '',
      videoDuration: (json['videoDuration'] as num?)?.toDouble(),
    );
  }

  /// The id of a server object, sent as `_id` or `id`. Null when missing.
  static String? idOf(Map<String, dynamic>? json) {
    if (json == null) return null;
    final value = json['_id'] ?? json['id'];
    final text = value?.toString() ?? '';
    return text.isEmpty ? null : text;
  }

  static String _text(Object? value, String fallback) {
    final text = value?.toString() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static String _firstText(List<Object?> values, String fallback) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return fallback;
  }

  /// "Just now", "5m ago", "3h ago", "2d ago" or a date. Used by the lists
  /// (notifications, messages, inquiries) too.
  static String timeAgo(String? isoDate) => _relativeAge(isoDate);

  static String _relativeAge(String? createdAt) {
    final date = createdAt == null ? null : DateTime.tryParse(createdAt);
    if (date == null) return 'Just now';
    final difference = DateTime.now().difference(date.toLocal());
    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inHours < 1) return '${difference.inMinutes}m ago';
    if (difference.inDays < 1) return '${difference.inHours}h ago';
    if (difference.inDays < 7) return '${difference.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }

  String get storageKey => id ?? '\u001f$platform\u001f$seller\u001f$title';

  /// Extracted seller initials for avatar display
  String get initials {
    final trimmed = seller.trim();
    if (trimmed.isEmpty) return 'P';
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  /// First segment of location string before comma
  String get shortLocation {
    final trimmed = location.trim();
    if (trimmed.isEmpty) return '';
    final idx = trimmed.indexOf(',');
    return idx == -1 ? trimmed : trimmed.substring(0, idx);
  }

  /// Pre-formatted search string for high-performance filtering
  String get searchableText {
    return '$title $type $deal $seller $platform $location'.toLowerCase();
  }
}
