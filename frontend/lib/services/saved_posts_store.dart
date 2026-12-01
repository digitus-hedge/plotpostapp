import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/property_post.dart';
import 'api_service.dart';

/// Saved posts (bookmarks), in one place for every screen.
///
/// - Logged in: saves live on the account (/api/users/saved).
/// - Guests: saves are kept on the phone. After logging in they are moved
///   to the account once, then the phone copy is cleared.
class SavedPostsStore {
  SavedPostsStore._();

  static final SavedPostsStore instance = SavedPostsStore._();

  /// The phone list (post IDs). Same key as before, so existing guest
  /// bookmarks are kept.
  static const String phoneKey = 'plotpost_saved_post_keys';

  /// Keys ([PropertyPost.storageKey]) of the saved posts. Screens listen to
  /// this to redraw bookmark icons.
  final ValueNotifier<Set<String>> keys = ValueNotifier<Set<String>>(
    <String>{},
  );

  bool _loaded = false;
  bool _onAccount = false;
  Future<void>? _loading;

  bool get isLoaded => _loaded;

  bool isSaved(PropertyPost post) => keys.value.contains(post.storageKey);

  /// Server posts have MySQL ids (whole numbers); local-only saves don't.
  static bool _isServerId(String key) => RegExp(r'^[1-9]\d*$').hasMatch(key);

  /// Loads the saves. Call when the app opens and after logging in or out.
  Future<void> load() {
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final phone = prefs.getStringList(phoneKey) ?? <String>[];

    if (!await ApiService.isLoggedIn()) {
      _onAccount = false;
      keys.value = phone.toSet();
      _loaded = true;
      return;
    }

    // Move any phone saves to the account first (once). The phone copy is
    // kept if that fails, so nothing is lost.
    final ids = phone.where(_isServerId).toList();
    if (ids.isNotEmpty) {
      final result = await ApiService.importSavedPosts(ids);
      if (result['success'] == true) await prefs.remove(phoneKey);
    } else if (phone.isNotEmpty) {
      // Only keys of posts that were never on the server: nothing to move.
      await prefs.remove(phoneKey);
    }

    try {
      final saved = await ApiService.getSavedPosts();
      _onAccount = true;
      keys.value = saved.map((post) => post.storageKey).toSet();
      _loaded = true;
    } catch (_) {
      // Offline: try again next time a screen asks.
      _loaded = false;
    }
  }

  /// The saved posts with their full details, newest saved first.
  Future<List<PropertyPost>> fetchSavedPosts() async {
    await load();
    if (_onAccount) {
      final posts = await ApiService.getSavedPosts();
      keys.value = posts.map((post) => post.storageKey).toSet();
      return posts;
    }

    // Guests: the newest save is at the end of the phone list.
    final ids = keys.value.where(_isServerId).toList().reversed.toList();
    if (ids.isEmpty) return <PropertyPost>[];
    final posts = await ApiService.getPostsByIds(ids);

    // Posts that were deleted come back missing: forget them.
    final found = posts.map((post) => post.storageKey).toSet();
    final kept = keys.value
        .where((key) => !_isServerId(key) || found.contains(key))
        .toSet();
    if (kept.length != keys.value.length) {
      keys.value = kept;
      await _savePhoneList();
    }
    return posts;
  }

  /// Saves or unsaves [post]. Returns null when it worked, otherwise a
  /// message to show (the bookmark goes back to how it was).
  Future<String?> toggle(PropertyPost post) async {
    if (!_loaded) await load();

    final key = post.storageKey;
    final save = !keys.value.contains(key);
    _set(key, save);

    if (_onAccount) {
      final id = post.id;
      if (id == null) {
        _set(key, !save);
        return 'This post can\'t be saved.';
      }
      final result = await ApiService.setPostSaved(id, save);
      if (result['success'] != true) {
        _set(key, !save);
        return result['message']?.toString() ??
            'Could not update saved posts. Please try again.';
      }
      return null;
    }

    try {
      await _savePhoneList();
      return null;
    } catch (_) {
      _set(key, !save);
      return 'Could not update saved posts. Please try again.';
    }
  }

  void _set(String key, bool saved) {
    final next = Set<String>.from(keys.value);
    if (saved) {
      next
        ..remove(key)
        ..add(key); // newest last
    } else {
      next.remove(key);
    }
    keys.value = next;
  }

  Future<void> _savePhoneList() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(phoneKey, keys.value.toList());
  }
}
