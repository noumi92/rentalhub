import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/features/admin/data/datasources/admin_remote_data_source.dart';
import 'package:rentalhub/features/admin/domain/admin_permissions.dart';
import 'package:rentalhub/features/admin/presentation/widgets/admin_create_member_dialog.dart';
import 'package:rentalhub/features/admin/presentation/widgets/admin_team_members_tab.dart';

void main() {
  group('AdminRemoteDataSource.createAdminAccount', () {
    test('creates users/{uid} with admin_role and optional 2FA (totp_enabled: false)', () async {
      final fs = FakeFirebaseFirestore();
      final ds = AdminRemoteDataSource(firestore: fs);

      final member = await ds.createAdminAccount(
        fullName: 'Ali Ops',
        email: 'Ali.Ops@RentalHub.pk',
        password: 'TempPassword#123',
        adminRole: AdminPermissions.operations,
        sendPasswordReset: false,
        callerRole: AdminPermissions.superAdmin,
        createAuthUser: (email, password) async {
          expect(email, 'ali.ops@rentalhub.pk');
          expect(password, 'TempPassword#123');
          return 'uid_new_admin_1';
        },
      );

      expect(member.uid, 'uid_new_admin_1');
      expect(member.email, 'ali.ops@rentalhub.pk');
      expect(member.adminRole, AdminPermissions.operations);
      expect(member.totpEnabled, isFalse);

      final doc = await fs.collection('users').doc('uid_new_admin_1').get();
      expect(doc.exists, isTrue);
      expect(doc.data()?['role'], 'admin');
      expect(doc.data()?['admin_role'], AdminPermissions.operations);
      expect(doc.data()?['totp_enabled'], isFalse);
      expect(doc.data()?['full_name'], 'Ali Ops');
      expect(doc.data()?['is_onboarding_completed'], isTrue);
    });

    test('denies non-super_admin callers', () async {
      final fs = FakeFirebaseFirestore();
      final ds = AdminRemoteDataSource(firestore: fs);

      expect(
        () => ds.createAdminAccount(
          fullName: 'Blocked',
          email: 'blocked@rentalhub.pk',
          password: 'TempPassword#123',
          adminRole: AdminPermissions.support,
          callerRole: AdminPermissions.operations,
          createAuthUser: (_, __) async => 'should_not_run',
        ),
        throwsStateError,
      );
    });

    test('setAdminRole falls back to Firestore revoke when Cloud Functions unavailable', () async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('users').doc('uid_ops_1').set({
        'email': 'ops@rentalhub.pk',
        'role': 'admin',
        'admin_role': AdminPermissions.operations,
        'totp_enabled': false,
      });
      final ds = AdminRemoteDataSource(firestore: fs);

      await ds.setAdminRole(
        uid: 'uid_ops_1',
        adminRole: null,
        callerRole: AdminPermissions.superAdmin,
      );

      final doc = await fs.collection('users').doc('uid_ops_1').get();
      expect(doc.data()?['role'], 'customer');
      expect(doc.data()?.containsKey('admin_role'), isFalse);
    });
  });

  group('Admin Team Create Admin UI', () {
    testWidgets('shows + Create Admin & Reset Password when canManage is true', (tester) async {
      var createTapped = false;
      AdminTeamMember? resetTarget;

      const member = AdminTeamMember(
        uid: 'u1',
        email: 'ops@rentalhub.pk',
        adminRole: AdminPermissions.operations,
        totpEnabled: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdminTeamMembersTab(
              members: const [member],
              canManage: true,
              onCreateAdmin: () => createTapped = true,
              onSendPasswordReset: (m) => resetTarget = m,
              onResetTotp: (_) {},
              onRevoke: (_) {},
            ),
          ),
        ),
      );

      final createBtn = find.byKey(const ValueKey('admin_create_member_btn'));
      expect(createBtn, findsOneWidget);
      await tester.tap(createBtn);
      expect(createTapped, isTrue);

      final resetPwdBtn = find.byTooltip('Send password reset email');
      expect(resetPwdBtn, findsOneWidget);
      await tester.tap(resetPwdBtn);
      expect(resetTarget?.email, 'ops@rentalhub.pk');
    });

    testWidgets('showCreateAdminAccountDialog validates and returns form result', (tester) async {
      CreateAdminFormResult? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showCreateAdminAccountDialog(context);
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('create_admin_name')),
        'Sara Support',
      );
      await tester.enterText(
        find.byKey(const ValueKey('create_admin_email')),
        'sara@rentalhub.pk',
      );
      await tester.tap(find.byKey(const ValueKey('create_admin_submit')));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.fullName, 'Sara Support');
      expect(result!.email, 'sara@rentalhub.pk');
      expect(result!.adminRole, AdminPermissions.operations);
      expect(result!.password.length, greaterThanOrEqualTo(8));
      expect(result!.sendPasswordReset, isTrue);
    });
  });
}
