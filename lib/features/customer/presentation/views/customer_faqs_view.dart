import 'package:flutter/material.dart';

import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../widgets/support_faq_list.dart';

/// Dedicated customer FAQs screen with live search, separated from
/// Support Tickets so both screens stay focused and uncluttered.
class CustomerFaqsView extends StatefulWidget {
  const CustomerFaqsView({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<CustomerFaqsView> createState() => _CustomerFaqsViewState();
}

class _CustomerFaqsViewState extends State<CustomerFaqsView> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final query = _searchController.text.trim().toLowerCase();
    final faqs = <Map<String, String>>[
      {'q': l10n.supportFaqQ1, 'a': l10n.supportFaqA1},
      {'q': l10n.supportFaqQ2, 'a': l10n.supportFaqA2},
      {'q': l10n.supportFaqQ3, 'a': l10n.supportFaqA3},
      {'q': l10n.supportFaqQ4, 'a': l10n.supportFaqA4},
    ];
    final filtered = faqs
        .where((f) =>
            f['q']!.toLowerCase().contains(query) ||
            f['a']!.toLowerCase().contains(query))
        .toList();

    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: l10n.supportFaqTitle,
              onBack: widget.onBack,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: l10n.supportSearchHint,
                        filled: true,
                        fillColor: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                              ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SupportFaqList(faqs: filtered),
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
