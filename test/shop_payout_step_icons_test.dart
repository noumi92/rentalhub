import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:rentalhub/features/owner/presentation/widgets/onboarding/shop_payout_step_widget.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

void main() {
  testWidgets('payout step shows real brand logos, not generic wallet icons',
      (tester) async {
    final jazzAccount = TextEditingController();
    final jazzTitle = TextEditingController();
    final easyAccount = TextEditingController();
    final easyTitle = TextEditingController();
    final bankAccount = TextEditingController();
    final bankTitle = TextEditingController();
    addTearDown(() {
      jazzAccount.dispose();
      jazzTitle.dispose();
      easyAccount.dispose();
      easyTitle.dispose();
      bankAccount.dispose();
      bankTitle.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ShopPayoutStepWidget(
              jazzCashEnabled: true,
              onJazzCashToggle: (_) {},
              jazzCashAccount: jazzAccount,
              jazzCashTitle: jazzTitle,
              easyPaisaEnabled: true,
              onEasyPaisaToggle: (_) {},
              easyPaisaAccount: easyAccount,
              easyPaisaTitle: easyTitle,
              bankEnabled: true,
              onBankToggle: (_) {},
              selectedBankName: 'HBL',
              onBankNameChanged: (_) {},
              pakistaniBanks: const ['HBL', 'UBL'],
              bankAccountController: bankAccount,
              bankAccountTitle: bankTitle,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Both wallet brand logos resolve to bundled Images.
    final images = find.byType(Image);
    expect(images, findsNWidgets(2));
    // The bank card keeps the Material bank icon.
    expect(find.byIcon(Icons.account_balance_rounded), findsOneWidget);
    // No generic wallet icon remains on the payout step.
    expect(find.byIcon(Icons.wallet_rounded), findsNothing);
  });
}
