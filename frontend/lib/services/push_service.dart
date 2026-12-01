import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../screens/chat_screen.dart';
import '../screens/inquiries_screen.dart';
import '../screens/property_details_screen.dart';
import '../screens/seller_profile_screen.dart';
import 'api_client.dart';
import 'api_service.dart';

/// Phone alerts (Firebase Cloud Messaging), Android only.
///
/// - Firebase starts in main(). Without android/app/google-services.json
///   it can't start, and alerts are simply off; the rest of the app works.
/// - After login, the phone asks once for permission and its alert token is
///   sent to the server (POST /api/notifications/devices).
/// - Logging out removes the phone from the account and deletes the token.
/// - Tapping an alert opens the right screen: a chat, Buyer Inquiries, the
///   post, or the new follower's profile.
/// - While the app is open, alerts show as a bar at the bottom with "View"
///   (chat messages stay quiet; the chat screens refresh by themselves).
class PushService {
  PushService._();

  static final PushService instance = PushService._();

  bool _ready = false;
  bool _listening = false;
  String? _registeredToken;
  GlobalKey<NavigatorState>? _navigator;
  GlobalKey<ScaffoldMessengerState>? _messenger;

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// True when Firebase started (google-services.json is in the app).
  bool get isAvailable => _ready;

  /// Called once in main(), before runApp.
  Future<void> init({
    required GlobalKey<NavigatorState> navigatorKey,
    required GlobalKey<ScaffoldMessengerState> messengerKey,
  }) async {
    _navigator = navigatorKey;
    _messenger = messengerKey;
    if (!_supported) return;
    try {
      await Firebase.initializeApp();
      _ready = true;
    } catch (error) {
      debugPrint('Phone alerts are off (Firebase not set up): $error');
      return;
    }
    // Logging in from a prompt: this phone starts getting alerts.
    ApiService.loggedInChanged.addListener(() => start());
    // The login ended on its own (expired, logged out elsewhere): stop alerts here.
    ApiClient.sessionExpired.addListener(() => _forgetPhone());
  }

  /// Called when the home screen opens and after logging in. Safe to call
  /// many times.
  Future<void> start() async {
    if (!_ready || !await ApiService.isLoggedIn()) return;
    if (!_listening) {
      _listening = true;
      FirebaseMessaging.onMessage.listen(_showWhileOpen);
      FirebaseMessaging.onMessageOpenedApp.listen(_open);
      FirebaseMessaging.instance.onTokenRefresh.listen(_register);
      // The app was closed and opened by tapping an alert.
      try {
        final first = await FirebaseMessaging.instance.getInitialMessage();
        if (first != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _open(first));
        }
      } catch (_) {
        // Nothing to open.
      }
    }
    try {
      // Android 13 and newer ask "Allow PlotPost to send notifications?" once.
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _register(token);
    } catch (error) {
      debugPrint('Could not turn on phone alerts: $error');
    }
  }

  Future<void> _register(String token) async {
    if (!await ApiService.isLoggedIn()) return;
    if (await ApiService.registerPushDevice(token)) _registeredToken = token;
  }

  /// Logging out on this phone: the account stops sending alerts here.
  /// Call before the login is cleared (the server needs it).
  Future<void> signOut() async {
    if (!_ready) return;
    try {
      final token =
          _registeredToken ?? await FirebaseMessaging.instance.getToken();
      if (token != null) await ApiService.removePushDevice(token);
    } catch (_) {
      // Logging out must never fail because of this.
    }
    await _forgetPhone();
  }

  Future<void> _forgetPhone() async {
    _registeredToken = null;
    if (!_ready) return;
    try {
      // The old token stops working; the server drops it on its next try.
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  // ---------------------------------------------------------- while open

  void _showWhileOpen(RemoteMessage message) {
    if (message.data['type'] == 'message') return;
    final title = message.notification?.title?.trim() ?? '';
    final body = message.notification?.body?.trim() ?? '';
    final text = [title, body].where((part) => part.isNotEmpty).join(': ');
    if (text.isEmpty) return;
    _messenger?.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'View',
            onPressed: () => _open(message),
          ),
        ),
      );
  }

  // ---------------------------------------------------------- tapped

  void _open(RemoteMessage message) {
    final navigator = _navigator?.currentState;
    final context = navigator?.overlay?.context ?? _navigator?.currentContext;
    if (navigator == null || context == null) return;
    final data = message.data;
    final type = data['type']?.toString() ?? '';
    final postId = data['postId']?.toString() ?? '';

    if (type == 'message') {
      final senderId = data['senderId']?.toString() ?? '';
      if (senderId.isEmpty) return;
      final name = message.notification?.title?.trim();
      final shown = name == null || name.isEmpty ? 'Chat' : name;
      navigator.push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            recipientUserId: senderId,
            chatId: data['chatId']?.toString(),
            userName: shown,
            userInitials: shown.substring(0, 1).toUpperCase(),
          ),
        ),
      );
    } else if (type == 'enquiry') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const InquiriesScreen()),
      );
    } else if (type == 'follow') {
      final userId = data['userId']?.toString() ?? '';
      if (userId.isNotEmpty) openSellerProfile(context, userId: userId);
    } else if (postId.isNotEmpty) {
      // comment, listing (expires soon / expired), moderation
      openPostById(context, postId, fallbackLocation: 'Kozhikode');
    }
  }
}
