import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../../core/routing/route_names.dart';

/// Parsed deep-link target carried in an FCM `data` payload or local
/// notification payload.
class PushDeepLink {
  const PushDeepLink({
    this.announcementId,
    this.bookingId,
    this.recipientRole,
    this.route,
    this.type,
  });

  final String? announcementId;
  final String? bookingId;
  final String? recipientRole;
  final String? route;
  final String? type;

  static PushDeepLink? fromData(Map<String, dynamic> data) {
    String? pick(String key) {
      final v = data[key];
      if (v is String && v.trim().isNotEmpty) return v.trim();
      return null;
    }

    final announcementId = pick('announcementId');
    final bookingId = pick('bookingId') ?? pick('booking_id');
    final recipientRole = pick('recipientRole') ?? pick('recipient_role');
    final route = pick('route');
    final type = pick('type');

    if (announcementId == null &&
        bookingId == null &&
        (route == null || !route.startsWith('/'))) {
      return null;
    }
    return PushDeepLink(
      announcementId: announcementId,
      bookingId: bookingId,
      recipientRole: recipientRole,
      route: route,
      type: type,
    );
  }

  /// Resolves this payload to an in-app GoRouter path, or null if none applies.
  String? resolveRoute() {
    if (announcementId != null && announcementId!.isNotEmpty) {
      return RouteNames.customerAnnouncement
          .replaceFirst(':id', announcementId!);
    }
    if (route != null && route!.startsWith('/')) {
      return route;
    }
    if (bookingId != null && bookingId!.isNotEmpty) {
      if (recipientRole == 'owner') {
        return RouteNames.ownerNotifications;
      }
      if (recipientRole == 'admin') {
        return RouteNames.adminBookingDetail
            .replaceFirst(':bookingId', bookingId!);
      }
      return RouteNames.customerBookingDetail.replaceFirst(':id', bookingId!);
    }
    return null;
  }

  String toPayloadJson() => jsonEncode({
        if (announcementId != null) 'announcementId': announcementId,
        if (bookingId != null) 'bookingId': bookingId,
        if (recipientRole != null) 'recipientRole': recipientRole,
        if (route != null) 'route': route,
        if (type != null) 'type': type,
      });

  static PushDeepLink? fromPayloadJson(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        return fromData(decoded);
      }
    } catch (_) {}
    return null;
  }
}

/// Foreground OS heads-up notifications via `flutter_local_notifications`
/// with dedicated Android channels (`bookings`, `payments`, `announcements`)
/// and tap deep-linking. Safe no-op on web and in widget tests.
abstract final class LocalNotificationService {
  static const String bookingsChannelId = 'rentalhub_bookings';
  static const String paymentsChannelId = 'rentalhub_payments';
  static const String announcementsChannelId = 'rentalhub_announcements';

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static StreamController<PushDeepLink>? _tapController;
  static bool _initialized = false;

  static Stream<PushDeepLink> get deepLinkOpened {
    _tapController ??= StreamController<PushDeepLink>.broadcast();
    return _tapController!.stream;
  }

  /// Chooses the Android notification channel id for a given FCM payload type.
  static String channelForType(String? type) {
    return switch (type?.toLowerCase()) {
      'payment' || 'payment_proof' || 'refund' => paymentsChannelId,
      'announcement' || 'promo' || 'broadcast' => announcementsChannelId,
      _ => bookingsChannelId,
    };
  }

  static Future<void> start() async {
    if (_initialized || kIsWeb) return;
    _initialized = true;
    _tapController ??= StreamController<PushDeepLink>.broadcast();
    try {
      const androidInit =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        const InitializationSettings(
          android: androidInit,
          iOS: darwinInit,
          macOS: darwinInit,
        ),
        onDidReceiveNotificationResponse: (response) {
          final link = PushDeepLink.fromPayloadJson(response.payload);
          if (link != null) _tapController?.add(link);
        },
      );

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        const channels = [
          AndroidNotificationChannel(
            bookingsChannelId,
            'Bookings & Trips',
            description: 'Booking requests, approvals, handovers, and returns.',
            importance: Importance.high,
          ),
          AndroidNotificationChannel(
            paymentsChannelId,
            'Payments & Settlements',
            description: 'Payment proofs, deposits, and settlement updates.',
            importance: Importance.high,
          ),
          AndroidNotificationChannel(
            announcementsChannelId,
            'Announcements',
            description: 'Platform updates and broadcast announcements.',
            importance: Importance.defaultImportance,
          ),
        ];
        for (final ch in channels) {
          await androidImpl.createNotificationChannel(ch);
        }
      }

      FirebaseMessaging.onMessage.listen((message) {
        unawaited(showFromRemoteMessage(message));
      }, onError: (Object e) {
        debugPrint('Foreground FCM listener error: $e');
      });
    } catch (e) {
      debugPrint('LocalNotificationService start skipped: $e');
    }
  }

  static Future<void> showFromRemoteMessage(RemoteMessage message) async {
    if (kIsWeb) return;
    final title =
        message.notification?.title ?? (message.data['title'] as String?) ?? '';
    final body =
        message.notification?.body ?? (message.data['body'] as String?) ?? '';
    if (title.isEmpty && body.isEmpty) return;

    final link = PushDeepLink.fromData(message.data);
    final channelId = channelForType(
      (message.data['type'] as String?) ??
          (message.data['announcementId'] != null ? 'announcement' : null),
    );
    final channelName = switch (channelId) {
      paymentsChannelId => 'Payments & Settlements',
      announcementsChannelId => 'Announcements',
      _ => 'Bookings & Trips',
    };

    try {
      await _plugin.show(
        message.messageId?.hashCode ??
            DateTime.now().millisecondsSinceEpoch.remainder(100000),
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: link?.toPayloadJson(),
      );
    } catch (e) {
      debugPrint('Local notification show skipped: $e');
    }
  }
}
