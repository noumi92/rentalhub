import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'local_notification_service.dart';

/// Listens for taps on background/terminated FCM pushes
/// ([FirebaseMessaging.onMessageOpenedApp] + [getInitialMessage]) and
/// emits both legacy [announcementOpened] IDs and general [deepLinkOpened]
/// targets (announcements, bookings, or explicit routes).
class AnnouncementPushHandler {
  static StreamController<String>? _controller;
  static StreamController<PushDeepLink>? _deepLinkController;
  static bool _started = false;

  /// Announcement ids from tapped pushes, in arrival order.
  static Stream<String> get announcementOpened {
    _controller ??= StreamController<String>.broadcast();
    return _controller!.stream;
  }

  /// All parsed deep links from tapped background/terminated pushes.
  static Stream<PushDeepLink> get deepLinkOpened {
    _deepLinkController ??= StreamController<PushDeepLink>.broadcast();
    return _deepLinkController!.stream;
  }

  static void _handleMessage(RemoteMessage? message) {
    if (message == null) return;
    final id = message.data['announcementId'];
    if (id is String && id.isNotEmpty) {
      _controller?.add(id);
    }
    final link = PushDeepLink.fromData(message.data);
    if (link != null) {
      _deepLinkController?.add(link);
    }
  }

  static void start() {
    if (_started) return;
    _started = true;
    _controller ??= StreamController<String>.broadcast();
    _deepLinkController ??= StreamController<PushDeepLink>.broadcast();
    try {
      FirebaseMessaging.onMessageOpenedApp.listen(
        _handleMessage,
        onError: (Object e) {
          debugPrint('Announcement push listener failed: $e');
        },
      );
      unawaited(FirebaseMessaging.instance.getInitialMessage().then(
        _handleMessage,
        onError: (Object e) {
          debugPrint('Announcement initial message failed: $e');
        },
      ));
    } catch (e) {
      debugPrint('Announcement push handler skipped: $e');
    }
  }
}
