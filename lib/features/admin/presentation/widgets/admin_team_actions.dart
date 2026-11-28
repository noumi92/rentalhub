import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../data/datasources/admin_remote_data_source.dart';
import 'admin_confirm_dialog.dart';
import 'admin_create_member_dialog.dart';

/// Opens the Create Admin dialog, creates the Auth + Firestore admin user via
/// a secondary FirebaseApp (keeping the Super Admin signed in), and refreshes.
Future<void> runCreateAdminAccountFlow(
  BuildContext context, {
  required String? callerRole,
  required ValueChanged<bool> setWorking,
  required Future<void> Function() onCreated,
}) async {
  final form = await showCreateAdminAccountDialog(context);
  if (form == null || !context.mounted) return;
  setWorking(true);
  try {
    await sl<AdminRemoteDataSource>().createAdminAccount(
      fullName: form.fullName,
      email: form.email,
      password: form.password,
      adminRole: form.adminRole,
      sendPasswordReset: form.sendPasswordReset,
      callerRole: callerRole,
    );
    await onCreated();
    if (!context.mounted) return;
    final suffix = form.sendPasswordReset ? ' Password reset email sent.' : '';
    AppFeedback.showSuccess(
      context,
      'Admin account created for ${form.email}.$suffix',
    );
  } on FirebaseAuthException catch (e) {
    if (!context.mounted) return;
    final msg = switch (e.code) {
      'email-already-in-use' =>
        'An account with ${form.email} already exists.',
      'weak-password' => 'Password is too weak. Use at least 8 characters.',
      'invalid-email' => 'Invalid email address.',
      _ => e.message ?? 'Could not create admin account.',
    };
    AppFeedback.showError(context, msg);
  } catch (_) {
    if (!context.mounted) return;
    AppFeedback.showError(context, 'Could not create admin account.');
  } finally {
    if (context.mounted) setWorking(false);
  }
}

/// Confirms and sends a Firebase password-reset email to an admin member.
Future<void> runSendAdminPasswordResetFlow(
  BuildContext context, {
  required AdminTeamMember member,
  required String? callerRole,
  required ValueChanged<bool> setWorking,
}) async {
  final ok = await showAdminConfirmDialog(
    context,
    title: 'Send password reset email?',
    body: 'A password reset link will be emailed to ${member.email}.',
  );
  if (!ok || !context.mounted) return;
  setWorking(true);
  try {
    await sl<AdminRemoteDataSource>().sendAdminPasswordReset(
      email: member.email,
      callerRole: callerRole,
    );
    if (!context.mounted) return;
    AppFeedback.showSuccess(
      context,
      'Password reset email sent to ${member.email}.',
    );
  } catch (_) {
    if (!context.mounted) return;
    AppFeedback.showError(context, 'Could not send password reset email.');
  } finally {
    if (context.mounted) setWorking(false);
  }
}
