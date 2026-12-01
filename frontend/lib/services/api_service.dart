import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/property_post.dart';
import 'api_client.dart';
import 'google_auth_service.dart';
import 'push_service.dart';

typedef PostPublisher = Future<PropertyPost> Function(
  PropertyPost post,
  List<XFile> images,
);

/// What the home feed asks the server for. Empty / default values mean
/// "no filter".
class FeedFilters {
  const FeedFilters({
    this.platform = 'All',
    this.locality = '',
    this.query = '',
    this.types = const <String>{},
    this.deal = 'Any',
    this.minPrice,
    this.maxPrice,
    this.videoOnly = false,
    this.minBedrooms = 0,
    this.minArea,
    this.maxArea,
    this.feed = '',
  });

  final String platform;
  final String locality;
  final String query;
  final Set<String> types;
  final String deal;

  /// Rupees. Null = no limit.
  final int? minPrice, maxPrice;
  final bool videoOnly;
  final int minBedrooms;

  /// Square feet (the Filter screen converts cents). Null = no limit.
  final int? minArea, maxArea;

  /// 'following' = only sellers you follow (and your own posts).
  final String feed;

  /// GET /api/posts query parameters (names as the server reads them).
  Map<String, String> toQuery() => {
    if (platform.isNotEmpty && platform != 'All') 'platform': platform,
    if (locality.trim().isNotEmpty) 'locality': locality.trim(),
    if (query.trim().isNotEmpty) 'q': query.trim(),
    if (types.isNotEmpty) 'types': types.join(','),
    if (deal.isNotEmpty && deal != 'Any') 'deal': deal,
    if (minPrice != null) 'minPrice': '$minPrice',
    if (maxPrice != null) 'maxPrice': '$maxPrice',
    if (videoOnly) 'video': 'true',
    if (minBedrooms > 0) 'minBedrooms': '$minBedrooms',
    if (minArea != null) 'minArea': '$minArea',
    if (maxArea != null) 'maxArea': '$maxArea',
    if (feed.isNotEmpty) 'feed': feed,
  };
}

/// One page of the home feed.
class PostsPage {
  const PostsPage({
    required this.posts,
    required this.page,
    required this.hasMore,
    required this.total,
  });

  final List<PropertyPost> posts;
  final int page;
  final bool hasMore;
  final int total;
}

/// All the calls the screens make to the PlotPost server. Requests go
/// through [ApiClient], which handles the server address, timeouts and the
/// login token.
class ApiService {
  static String get baseUrl => ApiClient.baseUrl;

  /// Goes up by one whenever you block or unblock someone, so lists (feed,
  /// saved, comments) can reload without their posts.
  static final ValueNotifier<int> blockListChanged = ValueNotifier<int>(0);

  /// Goes up when someone logs in from a prompt (ensureLoggedIn), so lists
  /// loaded as a guest (hidden phone numbers) reload with the full details.
  static final ValueNotifier<int> loggedInChanged = ValueNotifier<int>(0);

  /// "/posts" + {"page": "2"} → "/posts?page=2" (values encoded).
  static String _withQuery(String path, Map<String, String> query) {
    if (query.isEmpty) return path;
    return '$path?${Uri(queryParameters: query).query}';
  }

  static List<Map<String, dynamic>> _maps(Object? value) => value is List
      ? value.whereType<Map<String, dynamic>>().toList()
      : <Map<String, dynamic>>[];

  static int _int(Object? value, [int fallback = 0]) =>
      value is num ? value.toInt() : fallback;

  // ------------------------------------------------------------------ posts

  /// One page of the home feed (10 posts by default), filtered on the server.
  /// Throws with a readable message if the server can't be reached.
  static Future<PostsPage> getPosts({
    int page = 1,
    int limit = 10,
    FeedFilters filters = const FeedFilters(),
  }) async {
    final query = {'page': '$page', 'limit': '$limit', ...filters.toQuery()};
    // Logged-in users also get isLiked for each post.
    final res = await ApiClient.get(_withQuery('/posts', query), auth: true);
    if (!res.success) throw Exception(res.message);
    final posts = res.data['posts'];
    if (posts is! List) {
      throw const FormatException('The server returned an invalid posts list.');
    }
    final list = _maps(posts).map(PropertyPost.fromJson).toList();
    return PostsPage(
      posts: list,
      page: _int(res.data['page'], page),
      hasMore: res.data['hasMore'] == true,
      total: _int(res.data['total'], list.length),
    );
  }

  /// The latest full copy of one post (for its details page).
  static Future<PropertyPost> getPost(String postId) async {
    final res = await ApiClient.get('/posts/$postId', auth: true);
    if (!res.success || res.data['post'] is! Map<String, dynamic>) {
      throw Exception(res.message);
    }
    return PropertyPost.fromJson(res.data['post'] as Map<String, dynamic>);
  }

  /// Posts by ID, in the order asked (a guest's saved posts). Deleted posts
  /// are left out.
  static Future<List<PropertyPost>> getPostsByIds(List<String> ids) async {
    final posts = <PropertyPost>[];
    // The server takes up to 100 at a time.
    for (var start = 0; start < ids.length; start += 100) {
      final end = start + 100 < ids.length ? start + 100 : ids.length;
      final chunk = ids.sublist(start, end);
      final res = await ApiClient.get(
        _withQuery('/posts/by-ids', {'ids': chunk.join(',')}),
        auth: true,
      );
      if (!res.success) throw Exception(res.message);
      posts.addAll(_maps(res.data['posts']).map(PropertyPost.fromJson));
    }
    return posts;
  }

  /// Likes (true) or unlikes (false) a post. Returns isLiked and likesCount.
  /// Counts a Call or WhatsApp tap ("call"), an Open-link tap ("link") or a
  /// share ("share") on [postId] for the seller's listing statistics
  /// (POST /posts/:id/contact; once a day per person). Failures are ignored.
  static Future<void> recordContact(String postId, String action) async {
    try {
      await ApiClient.post(
        '/posts/$postId/contact',
        body: {'action': action},
        auth: await isLoggedIn(),
      );
    } catch (_) {
      // Only statistics: never stop the call or share.
    }
  }

  static Future<Map<String, dynamic>> setPostLiked(
    String postId,
    bool like,
  ) async {
    final res = await ApiClient.post(
      '/posts/$postId/like',
      body: {'like': like},
      auth: true,
    );
    return res.toMap();
  }

  // --------------------------------------------------------------- comments

  /// GET /posts/:id/comments — newest first, 20 a page.
  static Future<Map<String, dynamic>> getComments(
    String postId, {
    int page = 1,
  }) async {
    final res = await ApiClient.get(
      _withQuery('/posts/$postId/comments', {'page': '$page'}),
      auth: true,
    );
    return res.toMap();
  }

  /// POST /posts/:id/comment { text } — returns the new comment.
  static Future<Map<String, dynamic>> addComment(
    String postId,
    String text,
  ) async {
    final res = await ApiClient.post(
      '/posts/$postId/comment',
      body: {'text': text},
      auth: true,
    );
    return res.toMap();
  }

  // ---------------------------------------------------------------- reports

  /// POST /posts/:id/report { reason, details }. [reason] must be one of the
  /// reasons on the Report sheet.
  static Future<Map<String, dynamic>> reportPost(
    String postId, {
    required String reason,
    String details = '',
  }) async {
    final res = await ApiClient.post(
      '/posts/$postId/report',
      body: {'reason': reason, 'details': details},
      auth: true,
    );
    return res.toMap();
  }

  /// Reports a comment: POST /posts/:id/comments/:commentId/report
  /// { reason, details }. [reason] is one of the person report reasons.
  static Future<Map<String, dynamic>> reportComment(
    String postId,
    String commentId, {
    required String reason,
    String details = '',
  }) async {
    final res = await ApiClient.post(
      '/posts/$postId/comments/$commentId/report',
      body: {'reason': reason, 'details': details},
      auth: true,
    );
    return res.toMap();
  }

  /// Reports a person: POST /users/:id/report { reason, details }.
  static Future<Map<String, dynamic>> reportUser(
    String userId, {
    required String reason,
    String details = '',
  }) async {
    final res = await ApiClient.post(
      '/users/$userId/report',
      body: {'reason': reason, 'details': details},
      auth: true,
    );
    return res.toMap();
  }

  // --------------------------------------------------------------- blocking

  /// Blocks (true) or unblocks (false) someone. You stop seeing their posts,
  /// comments and chats, and neither of you can message the other.
  static Future<Map<String, dynamic>> setUserBlocked(
    String userId,
    bool blocked,
  ) async {
    final res = blocked
        ? await ApiClient.post('/users/$userId/block', auth: true)
        : await ApiClient.delete('/users/$userId/block', auth: true);
    if (res.success) blockListChanged.value++;
    return res.toMap();
  }

  /// The people you blocked (`users`: _id, name, profileImage).
  static Future<Map<String, dynamic>> getBlockedUsers() async {
    final res = await ApiClient.get('/users/blocked', auth: true);
    return res.toMap();
  }

  // ------------------------------------------------------------ terms of use

  /// "Agree and continue" on the Terms of Use screen.
  static Future<Map<String, dynamic>> acceptTerms() async {
    final res = await ApiClient.post('/users/accept-terms', auth: true);
    if (res.success) {
      final user = await getUser() ?? <String, dynamic>{};
      await ApiClient.saveUser({
        ...user,
        'termsAcceptedAt': res.data['termsAcceptedAt'],
      });
    }
    return res.toMap();
  }

  // ----------------------------------------------------------- saved posts

  /// Your saved posts, newest saved first (sold and rented included).
  static Future<List<PropertyPost>> getSavedPosts() async {
    final res = await ApiClient.get('/users/saved', auth: true);
    if (!res.success) throw Exception(res.message);
    return _maps(res.data['savedPosts']).map(PropertyPost.fromJson).toList();
  }

  /// Saves (true) or unsaves (false) one post on your account.
  static Future<Map<String, dynamic>> setPostSaved(
    String postId,
    bool saved,
  ) async {
    final res = await ApiClient.post(
      '/users/saved/$postId',
      body: {'saved': saved},
      auth: true,
    );
    return res.toMap();
  }

  /// Moves saves kept on the phone onto your account (missing posts and
  /// ones already saved are skipped).
  static Future<Map<String, dynamic>> importSavedPosts(
    List<String> postIds,
  ) async {
    final res = await ApiClient.post(
      '/users/saved/import',
      body: {'postIds': postIds},
      auth: true,
    );
    return res.toMap();
  }

  // ---------------------------------------------------------- notifications

  /// GET /notifications?page= — 20 a page, newest first. The result has
  /// notifications, hasMore, unread and serverTime.
  static Future<Map<String, dynamic>> getNotifications({int page = 1}) async {
    final res = await ApiClient.get(
      _withQuery('/notifications', {'page': '$page'}),
      auth: true,
    );
    return res.toMap();
  }

  /// You've seen the list up to [upTo] (the serverTime the list came with):
  /// the bell goes back to zero.
  static Future<Map<String, dynamic>> markNotificationsSeen(
    String? upTo,
  ) async {
    final res = await ApiClient.post(
      '/notifications/seen',
      body: {if (upTo != null && upTo.isNotEmpty) 'upTo': upTo},
      auth: true,
    );
    return res.toMap();
  }

  // ------------------------------------------------------------------ chats

  /// Your chats, newest first, with the other person, last message and
  /// unread count.
  static Future<Map<String, dynamic>> getChats() async {
    final res = await ApiClient.get('/chats', auth: true);
    return res.toMap();
  }

  /// Opens (or starts) your chat with [userId], optionally about [postId].
  /// The result's `chat` has the chat `_id`.
  static Future<Map<String, dynamic>> startChat(
    String userId, {
    String? postId,
  }) async {
    final res = await ApiClient.post(
      '/chats',
      body: {
        'userId': userId,
        if (postId != null && postId.isNotEmpty) 'postId': postId,
      },
      auth: true,
    );
    return res.toMap();
  }

  /// The latest 30 messages, or only the ones newer than [afterId].
  static Future<Map<String, dynamic>> getChatMessages(
    String chatId, {
    String? afterId,
    String? beforeId,
  }) async {
    final res = await ApiClient.get(
      _withQuery('/chats/$chatId/messages', {
        if (afterId != null) 'after': afterId,
        if (beforeId != null) 'before': beforeId,
      }),
      auth: true,
    );
    return res.toMap();
  }

  static Future<Map<String, dynamic>> sendChatMessage(
    String chatId,
    String text, {
    String? postId,
  }) async {
    final res = await ApiClient.post(
      '/chats/$chatId/messages',
      body: {
        'text': text,
        if (postId != null && postId.isNotEmpty) 'postId': postId,
      },
      auth: true,
    );
    return res.toMap();
  }

  /// Clears the chat's unread count for you.
  static Future<Map<String, dynamic>> markChatRead(String chatId) async {
    final res = await ApiClient.post('/chats/$chatId/read', auth: true);
    return res.toMap();
  }

  // -------------------------------------------------------------- enquiries

  /// Show Interest: POST /enquiries.
  static Future<Map<String, dynamic>> sendEnquiry({
    required String postId,
    required String name,
    required String phone,
    required String email,
    required String message,
    required String contactMethod,
    required bool wantsVisit,
  }) async {
    final res = await ApiClient.post(
      '/enquiries',
      body: {
        'postId': postId,
        'name': name,
        'phone': phone,
        'email': email,
        'message': message,
        'contactMethod': contactMethod,
        'wantsVisit': wantsVisit,
      },
      auth: true,
    );
    return res.toMap();
  }

  /// Buyer Inquiries: enquiries on your posts, newest first, 30 a page.
  /// [method] is "Phone call", "WhatsApp" or "Email".
  static Future<Map<String, dynamic>> getReceivedEnquiries({
    int page = 1,
    bool unreadOnly = false,
    String? method,
  }) async {
    final res = await ApiClient.get(
      _withQuery('/enquiries/received', {
        'page': '$page',
        if (unreadOnly) 'unread': 'true',
        if (method != null && method.isNotEmpty) 'method': method,
      }),
      auth: true,
    );
    return res.toMap();
  }

  /// Enquiries you sent as a buyer, newest first.
  static Future<Map<String, dynamic>> getSentEnquiries() async {
    final res = await ApiClient.get('/enquiries/my', auth: true);
    return res.toMap();
  }

  /// The seller opened it: no longer counted as new.
  static Future<Map<String, dynamic>> markEnquiryRead(String enquiryId) async {
    final res = await ApiClient.patch(
      '/enquiries/$enquiryId',
      body: {'read': true},
      auth: true,
    );
    return res.toMap();
  }

  static String _imageMimeType(XFile image) {
    final mimeType = image.mimeType;
    if (mimeType != null && mimeType.startsWith('image/')) return mimeType;
    final name = image.name.toLowerCase();
    if (name.endsWith('.png')) return 'image/png';
    if (name.endsWith('.webp')) return 'image/webp';
    if (name.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  // Stage 2 replaces the base64 photos with Cloudinary uploads and removes
  // the local fallback below, so a failed publish is reported to the user.
  static Future<PropertyPost> savePost(
    PropertyPost post,
    List<XFile> images,
  ) async {
    final token = await getToken();

    // The photos in the order shown on the form: photos already online are
    // kept as they are, and each new photo is uploaded where it sits (so an
    // edit keeps the old photos and the cover you picked).
    bool isOnline(String path) =>
        path.startsWith('data:image/') ||
        path.startsWith('http://') ||
        path.startsWith('https://');

    Future<String> upload(XFile image) async {
      try {
        final uploadRes = await ApiClient.uploadImage('/upload', image);
        if (uploadRes.success && uploadRes.data['imageUrl'] != null) {
          return uploadRes.data['imageUrl'].toString();
        }
      } catch (_) {}
      final bytes = await image.readAsBytes();
      return 'data:${_imageMimeType(image)};base64,${base64Encode(bytes)}';
    }

    final newPhotos = List<XFile>.from(images);
    final imageUrls = <String>[];
    for (final path in post.imagePaths) {
      if (isOnline(path)) {
        imageUrls.add(path);
        continue;
      }
      final index = newPhotos.indexWhere((image) => image.path == path);
      if (index >= 0) imageUrls.add(await upload(newPhotos.removeAt(index)));
    }
    for (final image in newPhotos) {
      imageUrls.add(await upload(image));
    }

    if (token == null || token.isEmpty) {
      throw Exception(
        'Please log in or sign up to publish your property listing.',
      );
    }

    // The name shown on the post: empty means "use my account name", so a
    // later change of account name shows up on the post too.
    final accountName = ((await getUser())?['name'] ?? '').toString().trim();
    final sellerName = post.seller.trim() == accountName
        ? ''
        : post.seller.trim();

    try {
      final body = {
        'title': post.title,
        'type': post.type,
        'deal': post.deal,
        'price': post.price,
        'location': post.location,
        'description': post.description,
        'socialUrl': post.socialUrl,
        'sellerPhone': post.sellerPhone,
        'area': post.area,
        'bedrooms': post.bedrooms,
        'bathrooms': post.bathrooms,
        'platform': post.platform,
        'sellerName': sellerName,
        'video': post.video,
        'imageUrls': imageUrls,
        // The uploaded video ("" = none; on edit, "" removes it).
        'videoPublicId': post.videoPublicId,
      };
      const timeout = Duration(seconds: 60);
      final res = post.id == null
          ? await ApiClient.post(
              '/posts',
              body: body,
              auth: true,
              timeout: timeout,
            )
          : await ApiClient.put(
              '/posts/${post.id}',
              body: body,
              auth: true,
              timeout: timeout,
            );

      final expectedStatusCode = post.id == null ? 201 : 200;
      if (res.statusCode != expectedStatusCode || !res.success) {
        throw Exception(res.message);
      }
      if (res.data['post'] is! Map<String, dynamic>) {
        throw const FormatException('The server returned an invalid post.');
      }
      return PropertyPost.fromJson(res.data['post'] as Map<String, dynamic>);
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Could not publish the post: $e');
    }
  }

  /// Get user's own property posts from backend
  static Future<List<PropertyPost>> getMyPosts() async {
    if (!await isLoggedIn()) return [];
    final res = await ApiClient.get('/posts/my', auth: true);
    if (res.success && res.data['posts'] is List) {
      return (res.data['posts'] as List)
          .whereType<Map<String, dynamic>>()
          .map(PropertyPost.fromJson)
          .toList();
    }
    return [];
  }

  // ---------------------------------------------------------- phone alerts

  /// This phone gets alerts for the logged-in account.
  static Future<bool> registerPushDevice(String token) async {
    final res = await ApiClient.post(
      '/notifications/devices',
      body: {'token': token, 'platform': 'android'},
      auth: true,
    );
    return res.success;
  }

  /// This phone stops getting alerts (logging out).
  static Future<bool> removePushDevice(String token) async {
    final res = await ApiClient.delete(
      '/notifications/devices',
      body: {'token': token},
      auth: true,
    );
    return res.success;
  }

  /// Marks your listing "active", "sold" or "rented". Sold and rented
  /// listings leave the feed; marking one active again shows it for 90 days.
  /// Returns {success, message}.
  static Future<Map<String, dynamic>> setPostStatus(
    String postId,
    String status,
  ) async {
    final res = await ApiClient.patch(
      '/posts/$postId/status',
      body: {'status': status},
      auth: true,
    );
    return {'success': res.success, 'message': res.message};
  }

  /// Shows your active listing for another 90 days (from today).
  /// Returns {success, message}.
  static Future<Map<String, dynamic>> renewPost(String postId) async {
    final res = await ApiClient.post('/posts/$postId/renew', auth: true);
    return {'success': res.success, 'message': res.message};
  }

  /// Get count of user's enquiries from backend
  static Future<int> getMyEnquiriesCount() async {
    if (!await isLoggedIn()) return 0;
    final res = await ApiClient.get('/enquiries/my', auth: true);
    if (res.success && res.data['count'] is int)
      return res.data['count'] as int;
    return 0;
  }

  /// Delete a property post
  static Future<bool> deletePost(String postId) async {
    final res = await ApiClient.delete('/posts/$postId', auth: true);
    return res.success;
  }

  /// Get suggested sellers to follow
  static Future<List<Map<String, dynamic>>> getSuggestedSellers() async {
    final res = await ApiClient.get('/users/suggested-sellers');
    if (res.success && res.data['sellers'] is List) {
      return (res.data['sellers'] as List)
          .whereType<Map<String, dynamic>>()
          .toList();
    }
    return [];
  }

  // ------------------------------------------------------- seller profile

  /// A seller's public profile (GET /api/users/:id): name, photo, bio,
  /// agency, role, location, memberSince, stats {listings, soldOrRented,
  /// followers, following}, isFollowing, isYou, blockedByMe. Never their
  /// email or phone.
  static Future<Map<String, dynamic>> getPublicProfile(String userId) async {
    final res = await ApiClient.get('/users/$userId', auth: true);
    if (!res.success || res.data['user'] is! Map<String, dynamic>) {
      throw Exception(res.message);
    }
    return res.data['user'] as Map<String, dynamic>;
  }

  /// A seller's listings, newest first, 20 at a time. [sold] = the
  /// Sold / Rented tab; otherwise their live listings.
  static Future<PostsPage> getUserPosts(
    String userId, {
    bool sold = false,
    int page = 1,
  }) async {
    final query = {'tab': sold ? 'sold' : 'live', 'page': '$page'};
    final res = await ApiClient.get(
      _withQuery('/users/$userId/posts', query),
      auth: true,
    );
    if (!res.success || res.data['posts'] is! List) {
      throw Exception(res.message);
    }
    final list = _maps(res.data['posts'] as List)
        .map(PropertyPost.fromJson)
        .toList();
    return PostsPage(
      posts: list,
      page: _int(res.data['page'], page),
      hasMore: res.data['hasMore'] == true,
      total: _int(res.data['total'], list.length),
    );
  }

  /// Follow or unfollow a user
  static Future<bool> toggleFollow(String userId, bool follow) async {
    final res = follow
        ? await ApiClient.post('/users/$userId/follow', auth: true)
        : await ApiClient.delete('/users/$userId/follow', auth: true);
    return res.success;
  }

  // ------------------------------------------------------------------- auth

  /// Register user. On success the session is saved and the server emails a
  /// 6-digit verification code (`verificationEmailSent` in the result).
  static Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    bool acceptTerms = false,
  }) async {
    final res = await ApiClient.post(
      '/auth/register',
      body: {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
        // The "I agree to the Terms of Use" checkbox.
        'acceptTerms': acceptTerms,
      },
    );
    if (res.success) await ApiClient.saveSession(res.data);
    return res.toMap();
  }

  /// Login user
  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final res = await ApiClient.post(
      '/auth/login',
      body: {'email': email.trim().toLowerCase(), 'password': password},
    );
    if (res.success) await ApiClient.saveSession(res.data);
    return res.toMap();
  }

  /// Signs in with the phone's Google account and creates the PlotPost
  /// account on first use. Returns success false with a message if the user
  /// cancels or Google sign-in isn't set up.
  static Future<Map<String, dynamic>> signInWithGoogle() async {
    final google = await GoogleAuthService.getIdToken();
    if (google.idToken == null) {
      return {
        'success': false,
        'cancelled': google.cancelled,
        'message': google.message,
      };
    }
    final res = await ApiClient.post(
      '/auth/google',
      body: {'idToken': google.idToken},
    );
    if (res.success) {
      await ApiClient.saveSession(res.data);
    } else {
      await GoogleAuthService.signOut();
    }
    return res.toMap();
  }

  /// Emails a 6-digit reset code (the answer is the same whether or not the
  /// email has an account).
  static Future<Map<String, dynamic>> forgotPassword(String email) async {
    final res = await ApiClient.post(
      '/auth/forgot-password',
      body: {'email': email.trim().toLowerCase()},
    );
    return res.toMap();
  }

  /// Sets a new password with the emailed code and logs the user in.
  static Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final res = await ApiClient.post(
      '/auth/reset-password',
      body: {
        'email': email.trim().toLowerCase(),
        'code': code.trim(),
        'newPassword': newPassword,
      },
    );
    if (res.success) await ApiClient.saveSession(res.data);
    return res.toMap();
  }

  static Future<Map<String, dynamic>> verifyEmail(String code) async {
    final res = await ApiClient.post(
      '/auth/verify-email',
      body: {'code': code.trim()},
      auth: true,
    );
    if (res.success && res.data['user'] is Map<String, dynamic>) {
      await ApiClient.saveUser(res.data['user'] as Map<String, dynamic>);
    }
    return res.toMap();
  }

  static Future<Map<String, dynamic>> resendVerification() async {
    final res = await ApiClient.post('/auth/resend-verification', auth: true);
    return res.toMap();
  }

  /// [currentPassword] can be empty for Google accounts that never set one.
  /// Other devices are logged out; this one stays logged in.
  static Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await ApiClient.post(
      '/auth/change-password',
      body: {
        if (currentPassword.isNotEmpty) 'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
      auth: true,
    );
    if (res.success) await ApiClient.saveSession(res.data);
    return res.toMap();
  }

  // ---------------------------------------------------------------- profile

  /// Fetch User Profile
  static Future<Map<String, dynamic>> getProfile() async {
    if (!await isLoggedIn()) {
      final localUser = await getUser();
      if (localUser != null) return {'success': true, 'user': localUser};
      return {'success': false, 'message': 'Not logged in'};
    }
    final res = await ApiClient.get('/users/profile', auth: true);
    if (res.success && res.data['user'] is Map<String, dynamic>) {
      await ApiClient.saveUser(res.data['user'] as Map<String, dynamic>);
      return res.toMap();
    }
    // Offline: show the last saved copy instead of an empty profile.
    final localUser = await getUser();
    if (res.statusCode == 0 && localUser != null) {
      return {'success': true, 'user': localUser, 'offline': true};
    }
    return res.toMap();
  }

  /// Update User Profile. Only the fields given are changed.
  static Future<Map<String, dynamic>> updateProfile({
    String? name,
    String? phone,
    String? bio,
    String? agency,
    String? designation,
    String? location,
    String? profileImage,
  }) async {
    if (!await isLoggedIn()) {
      return {
        'success': false,
        'message': 'Please log in to edit your profile.',
      };
    }
    final res = await ApiClient.put(
      '/users/profile',
      body: {
        if (name != null) 'name': name,
        if (phone != null) 'phone': phone,
        if (bio != null) 'bio': bio,
        if (agency != null) 'agency': agency,
        if (designation != null) 'designation': designation,
        if (location != null) 'location': location,
        // Only web links are accepted; new photos go through uploadProfilePhoto.
        if (profileImage != null && profileImage.startsWith('http'))
          'profileImage': profileImage,
      },
      auth: true,
    );
    if (res.success && res.data['user'] is Map<String, dynamic>) {
      await ApiClient.saveUser(res.data['user'] as Map<String, dynamic>);
    }
    return res.toMap();
  }

  static Future<Map<String, dynamic>> uploadProfilePhoto(XFile image) async {
    final res = await ApiClient.uploadImage('/users/profile/photo', image);
    if (res.success && res.data['user'] is Map<String, dynamic>) {
      await ApiClient.saveUser(res.data['user'] as Map<String, dynamic>);
    }
    return res.toMap();
  }

  static Future<Map<String, dynamic>> deleteProfilePhoto() async {
    final res = await ApiClient.delete('/users/profile/photo', auth: true);
    if (res.success && res.data['user'] is Map<String, dynamic>) {
      await ApiClient.saveUser(res.data['user'] as Map<String, dynamic>);
    }
    return res.toMap();
  }

  /// Saves account settings toggles: pushNotifications, emailInquiries,
  /// showPhoneNumber.
  static Future<Map<String, dynamic>> updateSettings(
    Map<String, bool> settings,
  ) async {
    final res = await ApiClient.patch(
      '/users/settings',
      body: settings,
      auth: true,
    );
    if (res.success && res.data['user'] is Map<String, dynamic>) {
      await ApiClient.saveUser(res.data['user'] as Map<String, dynamic>);
    }
    return res.toMap();
  }

  /// Permanently deletes the account. [confirmation] is the password, or
  /// the word DELETE for Google accounts without a password.
  static Future<Map<String, dynamic>> deleteAccount(String confirmation) async {
    final res = await ApiClient.delete(
      '/users/account',
      body: confirmation == 'DELETE'
          ? {'confirm': 'DELETE'}
          : {'password': confirmation},
      auth: true,
    );
    if (res.success) {
      await GoogleAuthService.signOut();
      await ApiClient.clearSession();
    }
    return res.toMap();
  }

  // ---------------------------------------------------------------- session

  static Future<String?> getToken() => ApiClient.accessToken();

  /// The logged-in account's id, or null for guests.
  static Future<String?> currentUserId() async {
    if (!await isLoggedIn()) return null;
    return PropertyPost.idOf(await getUser());
  }

  /// Updates the saved copy of the logged-in account (e.g. email confirmed).
  static Future<void> saveCachedUser(Map<String, dynamic> user) =>
      ApiClient.saveUser(user);

  static Future<Map<String, dynamic>?> getUser() async {
    final prefs = await SharedPreferences.getInstance();
    final userStr = prefs.getString(ApiClient.userKey);
    if (userStr == null) return null;
    try {
      return jsonDecode(userStr) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isLoggedIn() async {
    final access = await ApiClient.accessToken();
    final refresh = await ApiClient.refreshToken();
    return (access != null && access.isNotEmpty) ||
        (refresh != null && refresh.isNotEmpty);
  }

  /// Ends this device's session on the server (best effort) and clears it
  /// locally, even when offline.
  static Future<void> logout() async {
    // This phone stops getting alerts for the account (needs the login, so first).
    await PushService.instance.signOut();
    final refresh = await ApiClient.refreshToken();
    if (refresh != null && refresh.isNotEmpty) {
      await ApiClient.post(
        '/auth/logout',
        body: {'refreshToken': refresh},
        timeout: const Duration(seconds: 5),
      );
    }
    await GoogleAuthService.signOut();
    await ApiClient.clearSession();
  }
}
