import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rentalhub/core/error/exceptions.dart';
import 'package:rentalhub/core/network/firestore_service.dart';
import 'package:rentalhub/features/auth/data/datasources/auth_remote_data_source.dart';

void main() {
  group('Mobile app blocks admin accounts from signing in', () {
    test('super_admin sign-in on mobile is rejected without polluting Firestore or prefs', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fs = FakeFirebaseFirestore();
      const adminUid = 'admin_uid_1';

      await fs.collection('users').doc(adminUid).set({
        'uid': adminUid,
        'email': 'super@rentalhub.pk',
        'role': 'admin',
        'admin_role': 'super_admin',
        'totp_enabled': false,
      });

      final mockAuth = MockFirebaseAuth(
        mockUser: MockUser(uid: adminUid, email: 'super@rentalhub.pk'),
      );
      final ds = AuthRemoteDataSource(
        prefs: prefs,
        auth: mockAuth,
        firestore: fs,
        firestoreService: FirestoreService(firestore: fs),
      );

      await expectLater(
        () => ds.signInWithEmail(
          email: 'super@rentalhub.pk',
          password: 'password123',
        ),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            'message',
            AuthRemoteDataSource.adminMobileBlockedMessage,
          ),
        ),
      );

      // Signed out of FirebaseAuth and no local session persisted.
      expect(mockAuth.currentUser, isNull);
      expect(ds.isLoggedIn, isFalse);

      // Super Admin Firestore doc remains clean (no mobile customer fields).
      final doc = await fs.collection('users').doc(adminUid).get();
      expect(doc.data()?.containsKey('trust_score'), isFalse);
      expect(doc.data()?.containsKey('total_trips'), isFalse);
      expect(doc.data()?.containsKey('fcm_token'), isFalse);
      expect(doc.data()?['admin_role'], 'super_admin');
    });

    test('regular customer sign-in on mobile still succeeds', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fs = FakeFirebaseFirestore();
      const customerUid = 'cust_uid_1';

      await fs.collection('users').doc(customerUid).set({
        'uid': customerUid,
        'email': 'ali@example.com',
        'full_name': 'Ali',
        'role': 'customer',
        'is_onboarding_completed': true,
      });

      final mockAuth = MockFirebaseAuth(
        mockUser: MockUser(uid: customerUid, email: 'ali@example.com'),
      );
      final ds = AuthRemoteDataSource(
        prefs: prefs,
        auth: mockAuth,
        firestore: fs,
        firestoreService: FirestoreService(firestore: fs),
      );

      final user = await ds.signInWithEmail(
        email: 'ali@example.com',
        password: 'password123',
      );
      expect(user.uid, customerUid);
      expect(ds.isLoggedIn, isTrue);
    });
  });
}
