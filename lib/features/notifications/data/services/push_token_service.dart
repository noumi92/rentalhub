import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// Manages Firebase Cloud Messaging (FCM) device token registration,
/// multi-device token arrays (`fcm_tokens`), sign-out cleanup, and
/// role/city topic subscriptions (`all_users`, `role_<role>`, `city_<slug>`).
///
/// Every failure is swallowed so push setup never blocks sign-in or sign-out.
abstract final class PushTokenService {
  static bool _refreshListenerStarted = false;
  static final Set<String> _subscribedTopics = <String>{};

  /// Normalizes a city or role string into a valid FCM topic slug
  /// (`[a-z0-9_]`), returning empty if no valid characters remain.
  static String topicSlug(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  /// Computes the FCM topics a user should be subscribed to.
  static List<String> topicsFor({String? role, String? city}) {
    final topics = <String>['all_users'];
    final roleSlug = role == null ? '' : topicSlug(role);
    if (roleSlug.isNotEmpty) {
      topics.add('role_$roleSlug');
    }
    final citySlug = city == null ? '' : topicSlug(city);
    if (citySlug.isNotEmpty) {
      topics.add('city_$citySlug');
    }
    return topics;
  }

  static Future<void> registerToken({
    String? role,
    String? city,
    FirebaseFirestore? firestore,
    String? uidOverride,
    Future<String?> Function()? tokenProvider,
    Future<void> Function(String topic)? subscribeToTopic,
  }) async {
    try {
      final uid = uidOverride ?? FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) return;

      final fs = firestore ?? FirebaseFirestore.instance;
      String? token;
      if (tokenProvider != null) {
        token = await tokenProvider();
      } else {
        final messaging = FirebaseMessaging.instance;
        await messaging.requestPermission();
        token = await messaging.getToken();
      }
      if (token == null || token.isEmpty) return;

      await fs.collection('users').doc(uid).set({
        'fcm_token': token,
        'fcm_tokens': FieldValue.arrayUnion([token]),
        'fcm_token_updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Resolve role/city from Firestore if caller didn't pass them.
      var resolvedRole = role?.trim();
      var resolvedCity = city?.trim();
      if ((resolvedRole == null || resolvedRole.isEmpty) ||
          (resolvedCity == null || resolvedCity.isEmpty)) {
        try {
          final userSnap = await fs.collection('users').doc(uid).get();
          final data = userSnap.data();
          if (data != null) {
            resolvedRole ??= (data['role'] as String?)?.trim();
            resolvedCity ??= (data['city'] as String?)?.trim();
          }
        } catch (_) {}
      }

      if (!kIsWeb || subscribeToTopic != null) {
        final subscribe = subscribeToTopic ??
            (String t) => FirebaseMessaging.instance.subscribeToTopic(t);
        for (final topic in topicsFor(role: resolvedRole, city: resolvedCity)) {
          try {
            await subscribe(topic);
            _subscribedTopics.add(topic);
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('Push token registration skipped: $e');
    }
  }

  /// Removes this device's FCM token from `users/{uid}.fcm_tokens` and
  /// unsubscribes from role/city topics on sign-out so logged-out devices
  /// stop receiving account alerts.
  static Future<void> unregisterToken({
    FirebaseFirestore? firestore,
    String? uidOverride,
    Future<String?> Function()? tokenProvider,
    Future<void> Function(String topic)? unsubscribeFromTopic,
  }) async {
    try {
      final uid = uidOverride ?? FirebaseAuth.instance.currentUser?.uid;
      final fs = firestore ?? FirebaseFirestore.instance;
      String? token;
      try {
        token = tokenProvider != null
            ? await tokenProvider()
            : await FirebaseMessaging.instance.getToken();
      } catch (_) {}

      if (uid != null && uid.isNotEmpty && token != null && token.isNotEmpty) {
        await fs.collection('users').doc(uid).set({
          'fcm_tokens': FieldValue.arrayRemove([token]),
          'fcm_token_updated_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }

      if (!kIsWeb || unsubscribeFromTopic != null) {
        final unsubscribe = unsubscribeFromTopic ??
            (String t) => FirebaseMessaging.instance.unsubscribeFromTopic(t);
        final toDrop = _subscribedTopics
            .where((t) => t != 'all_users')
            .toList(growable: false);
        for (final topic in toDrop) {
          try {
            await unsubscribe(topic);
            _subscribedTopics.remove(topic);
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('Push token unregistration skipped: $e');
    }
  }

  static void startRefreshListener() {
    if (_refreshListenerStarted) return;
    _refreshListenerStarted = true;
    FirebaseMessaging.instance.onTokenRefresh.listen((_) {
      registerToken();
    }, onError: (Object e) {
      debugPrint('Push token refresh failed: $e');
    });
  }
}
