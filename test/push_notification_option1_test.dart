import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentalhub/core/settings/app_settings_cubit.dart';
import 'package:rentalhub/features/notifications/data/services/local_notification_service.dart';
import 'package:rentalhub/features/notifications/data/services/push_token_service.dart';

void main() {
  group('PushTokenService (Option 1 — multi-device tokens & topics)', () {
    test('topicSlug normalizes city and role names safely', () {
      expect(PushTokenService.topicSlug('Lahore'), 'lahore');
      expect(PushTokenService.topicSlug('  Dera Ghazi Khan! '), 'dera_ghazi_khan');
      expect(PushTokenService.topicSlug('   '), '');
    });

    test('topicsFor builds all_users + role + city topics', () {
      expect(
        PushTokenService.topicsFor(role: 'owner', city: 'Islamabad'),
        ['all_users', 'role_owner', 'city_islamabad'],
      );
      expect(
        PushTokenService.topicsFor(role: 'customer'),
        ['all_users', 'role_customer'],
      );
    });

    test('registerToken stores multi-device fcm_tokens and subscribes to topics', () async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('users').doc('u1').set({
        'role': 'owner',
        'city': 'Lahore',
      });
      final subscribed = <String>[];

      await PushTokenService.registerToken(
        firestore: fs,
        uidOverride: 'u1',
        tokenProvider: () async => 'tok_device_1',
        subscribeToTopic: (t) async => subscribed.add(t),
      );
      await PushTokenService.registerToken(
        firestore: fs,
        uidOverride: 'u1',
        tokenProvider: () async => 'tok_device_2',
        subscribeToTopic: (_) async {},
      );

      final doc = await fs.collection('users').doc('u1').get();
      expect(doc.data()?['fcm_token'], 'tok_device_2');
      expect(
        List<String>.from(doc.data()?['fcm_tokens'] as List),
        containsAll(['tok_device_1', 'tok_device_2']),
      );
      expect(subscribed, ['all_users', 'role_owner', 'city_lahore']);

      final unsubscribed = <String>[];
      await PushTokenService.unregisterToken(
        firestore: fs,
        uidOverride: 'u1',
        tokenProvider: () async => 'tok_device_2',
        unsubscribeFromTopic: (t) async => unsubscribed.add(t),
      );

      final after = await fs.collection('users').doc('u1').get();
      expect(
        List<String>.from(after.data()?['fcm_tokens'] as List),
        ['tok_device_1'],
      );
      expect(unsubscribed, containsAll(['role_owner', 'city_lahore']));
      expect(unsubscribed, isNot(contains('all_users')));
    });
  });

  group('PushDeepLink & LocalNotificationService', () {
    test('resolves announcement, booking, and explicit route deep links', () {
      final ann = PushDeepLink.fromData({'announcementId': 'ann_42'});
      expect(ann?.resolveRoute(), '/customer/announcement/ann_42');

      final custBooking = PushDeepLink.fromData({'bookingId': 'bk_99'});
      expect(custBooking?.resolveRoute(), '/customer/bookings/bk_99');

      final ownerBooking = PushDeepLink.fromData({
        'bookingId': 'bk_99',
        'recipientRole': 'owner',
      });
      expect(ownerBooking?.resolveRoute(), '/owner/notifications');

      final explicit = PushDeepLink.fromData({'route': '/customer/wallet'});
      expect(explicit?.resolveRoute(), '/customer/wallet');

      final roundTrip = PushDeepLink.fromPayloadJson(ann!.toPayloadJson());
      expect(roundTrip?.resolveRoute(), '/customer/announcement/ann_42');
    });

    test('maps payload types to dedicated Android channels', () {
      expect(
        LocalNotificationService.channelForType('payment_proof'),
        LocalNotificationService.paymentsChannelId,
      );
      expect(
        LocalNotificationService.channelForType('announcement'),
        LocalNotificationService.announcementsChannelId,
      );
      expect(
        LocalNotificationService.channelForType('booking_request'),
        LocalNotificationService.bookingsChannelId,
      );
    });
  });

  group('AppSettingsCubit Firestore notification preference sync', () {
    test('syncs notification_prefs map to users/{uid}', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fs = FakeFirebaseFirestore();
      final cubit = AppSettingsCubit(prefs: prefs);

      await cubit.setNotificationPreference(
        NotificationPreference.paymentProofs,
        false,
        firestore: fs,
        uidOverride: 'owner_1',
      );

      final doc = await fs.collection('users').doc('owner_1').get();
      final map = doc.data()?['notification_prefs'] as Map<String, dynamic>?;
      expect(map, isNotNull);
      expect(map?['payment_proofs'], isFalse);
      expect(map?['booking_requests'], isTrue);
      expect(map?['handover'], isTrue);
      expect(map?['returns'], isTrue);
      expect(map?['maintenance'], isTrue);
    });
  });
}
