import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../widgets/sos_button.dart';
import '../widgets/sos_emergency_option.dart';

/// Dedicated Emergency (SOS) screen: Police 15 (with confirmation dialog)
/// and Rescue 1122. Showroom contact & live location sharing now live on
/// each relevant Booking Detail screen.
class CustomerSosView extends StatefulWidget {
  final VoidCallback? onBack;

  const CustomerSosView({super.key, this.onBack});

  @override
  State<CustomerSosView> createState() => _CustomerSosViewState();
}

class _CustomerSosViewState extends State<CustomerSosView> {
  Future<void> _callNumber(String number, String label) async {
    final l10n = AppLocalizations.of(context)!;
    final uri = Uri(scheme: 'tel', path: number);
    if (!await launchUrl(uri)) {
      if (mounted) {
        AppFeedback.showError(context, l10n.sosCallError(label));
      }
    }
  }

  Future<void> _confirmAndCallPolice() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.sosCallPoliceConfirm),
        content: Text(l10n.sosCallPoliceConfirmHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.sosCallPolice),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _callNumber('15', l10n.sosPolice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: l10n.sosTitle,
              onBack: widget.onBack,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                child: Column(
                  children: [
                    SosButton(onTap: _confirmAndCallPolice),
                    const SizedBox(height: 16),
                    Text(
                      l10n.sosPress,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.dangerTextFor(
                              Theme.of(context).brightness,
                            ),
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.sosExplainer,
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(height: 1.4),
                    ),
                    const SizedBox(height: 24),
                    SosEmergencyOption(
                      icon: Icons.local_police_rounded,
                      title: l10n.sosCallPoliceEmergency,
                      subtitle: l10n.sosPoliceSubtitle,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.primaryContainer
                          : AppColors.primary,
                      onTap: () => _callNumber('15', l10n.sosPolice),
                    ),
                    const SizedBox(height: 10),
                    SosEmergencyOption(
                      icon: Icons.medical_services_rounded,
                      title: l10n.sosCallRescue,
                      subtitle: l10n.sosRescueSubtitle,
                      color: AppColors.secondary,
                      onTap: () => _callNumber('1122', l10n.sosRescue),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
