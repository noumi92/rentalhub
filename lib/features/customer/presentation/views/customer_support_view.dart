import 'package:flutter/material.dart';

import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../widgets/customer_ticket_history_list.dart';
import '../widgets/support_ticket_form.dart';

/// Clean, focused Customer Support Tickets screen (matching the Admin Panel's
/// `support_tickets` system): submit a new support ticket and track your
/// existing tickets & replies. FAQs, Emergency SOS, and Notifications live
/// in their own dedicated screens under Settings -> Help, Support & Alerts;
/// Showroom Contact & Share Location live inside each Booking Detail.
class CustomerSupportView extends StatelessWidget {
  final VoidCallback? onFileDispute;
  final VoidCallback? onOpenSos;
  final VoidCallback? onBack;

  const CustomerSupportView({
    super.key,
    this.onFileDispute,
    this.onOpenSos,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: l10n.supportTitle,
              onBack: onBack,
            ),
            const Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SupportTicketForm(),
                    SizedBox(height: 20),
                    CustomerTicketHistoryList(),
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
