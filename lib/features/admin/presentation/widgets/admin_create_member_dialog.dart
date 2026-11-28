import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/widgets/app_feedback.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/admin_permissions.dart';

class CreateAdminFormResult {
  const CreateAdminFormResult({
    required this.fullName,
    required this.email,
    required this.password,
    required this.adminRole,
    required this.sendPasswordReset,
  });

  final String fullName;
  final String email;
  final String password;
  final String adminRole;
  final bool sendPasswordReset;
}

/// Dialog allowing a Super Admin to create a new admin account directly
/// inside the Admin Panel without losing their own session.
Future<CreateAdminFormResult?> showCreateAdminAccountDialog(
  BuildContext context,
) {
  return showDialog<CreateAdminFormResult>(
    context: context,
    builder: (_) => const _CreateAdminAccountDialog(),
  );
}

class _CreateAdminAccountDialog extends StatefulWidget {
  const _CreateAdminAccountDialog();

  @override
  State<_CreateAdminAccountDialog> createState() =>
      _CreateAdminAccountDialogState();
}

class _CreateAdminAccountDialogState extends State<_CreateAdminAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  late final TextEditingController _passwordCtrl;
  String _role = AdminPermissions.operations;
  bool _sendReset = true;

  static String _generateTempPassword() {
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789@#\$%';
    final rng = Random.secure();
    return List.generate(12, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  @override
  void initState() {
    super.initState();
    _passwordCtrl = TextEditingController(text: _generateTempPassword());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: const Text('Create Admin Account'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                key: const ValueKey('create_admin_name'),
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Full Name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey('create_admin_email'),
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                  hintText: 'ops@rentalhub.pk',
                ),
                validator: (v) {
                  final trimmed = v?.trim() ?? '';
                  if (trimmed.isEmpty || !trimmed.contains('@')) {
                    return 'Enter a valid email';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: const ValueKey('create_admin_role'),
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Admin Role'),
                items: const [
                  DropdownMenuItem(
                    value: AdminPermissions.operations,
                    child: Text('Operations (Shops, KYC, Fleet)'),
                  ),
                  DropdownMenuItem(
                    value: AdminPermissions.support,
                    child: Text('Support (Tickets, Disputes)'),
                  ),
                  DropdownMenuItem(
                    value: AdminPermissions.superAdmin,
                    child: Text('Super Admin (Full Access)'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _role = v);
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey('create_admin_password'),
                controller: _passwordCtrl,
                decoration: InputDecoration(
                  labelText: 'Temporary Password',
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Generate password',
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        onPressed: () => setState(
                          () => _passwordCtrl.text = _generateTempPassword(),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy password',
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: _passwordCtrl.text),
                          );
                          AppFeedback.showSuccess(
                            context,
                            'Temporary password copied.',
                          );
                        },
                      ),
                    ],
                  ),
                ),
                validator: (v) =>
                    (v == null || v.length < 8) ? 'Min 8 characters' : null,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Send password-reset email',
                  style: TextStyle(fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Recommended so the admin sets their own private password.',
                  style: TextStyle(fontSize: 11.5),
                ),
                value: _sendReset,
                onChanged: (v) => setState(() => _sendReset = v),
              ),
              const SizedBox(height: 4),
              Text(
                '2FA is optional — the new admin can sign in right away with email & password.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n?.cancel ?? 'Cancel'),
        ),
        FilledButton(
          key: const ValueKey('create_admin_submit'),
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop(CreateAdminFormResult(
              fullName: _nameCtrl.text.trim(),
              email: _emailCtrl.text.trim(),
              password: _passwordCtrl.text,
              adminRole: _role,
              sendPasswordReset: _sendReset,
            ));
          },
          child: const Text('Create Admin'),
        ),
      ],
    );
  }
}
