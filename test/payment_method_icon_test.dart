import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/core/widgets/payment_method_icon.dart';
import 'package:rentalhub/features/bookings/presentation/widgets/payment_account_card.dart';
import 'package:rentalhub/l10n/app_localizations.dart';

// Payment method brand icons: the real JazzCash / Easypaisa logos
// for wallet types, Material bank / cash icons otherwise, with a
// generic wallet icon for unknown types.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PaymentMethodIcon mapping', () {
    test('wallet types map to bundled logo assets', () {
      expect(PaymentMethodIcon.assetFor('jazzcash'),
          'assets/images/payment/jazzcash.png');
      expect(PaymentMethodIcon.assetFor('easypaisa'),
          'assets/images/payment/easypaisa.png');
    });

    test('bank, cash and unknown types have no logo asset', () {
      expect(PaymentMethodIcon.assetFor('bank'), isNull);
      expect(PaymentMethodIcon.assetFor('bank_transfer'), isNull);
      expect(PaymentMethodIcon.assetFor('cash'), isNull);
      expect(PaymentMethodIcon.assetFor('mystery'), isNull);
    });

    test('type matching is case-insensitive and trims whitespace', () {
      expect(PaymentMethodIcon.assetFor('JazzCash'),
          'assets/images/payment/jazzcash.png');
      expect(PaymentMethodIcon.assetFor('  EASYPAISA  '),
          'assets/images/payment/easypaisa.png');
      expect(PaymentMethodIcon.iconFor('BANK'),
          Icons.account_balance_rounded);
      expect(PaymentMethodIcon.iconFor(' Bank_Transfer '),
          Icons.account_balance_rounded);
    });

    test('non-logo types map to the right Material icons', () {
      expect(PaymentMethodIcon.iconFor('bank'),
          Icons.account_balance_rounded);
      expect(PaymentMethodIcon.iconFor('bank_transfer'),
          Icons.account_balance_rounded);
      expect(PaymentMethodIcon.iconFor('cash'), Icons.payments_rounded);
      expect(PaymentMethodIcon.iconFor('unknown'),
          Icons.account_balance_wallet_rounded);
    });
  });

  group('PaymentMethodIcon brand colours', () {
    testWidgets('jazzcash is red, easypaisa and cash are green',
        (tester) async {
      late BuildContext captured;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) {
          captured = context;
          return const SizedBox.shrink();
        }),
      ));
      expect(PaymentMethodIcon.brandColorFor(captured, 'jazzcash'),
          const Color(0xFFEE2327));
      expect(PaymentMethodIcon.brandColorFor(captured, 'easypaisa'),
          const Color(0xFF22B05C));
      expect(PaymentMethodIcon.brandColorFor(captured, 'cash'),
          const Color(0xFF2E7D32));
    });

    testWidgets('bank and unknown types use the theme onSurface',
        (tester) async {
      late BuildContext captured;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) {
          captured = context;
          return const SizedBox.shrink();
        }),
      ));
      final onSurface = Theme.of(captured).colorScheme.onSurface;
      expect(PaymentMethodIcon.brandColorFor(captured, 'bank'), onSurface);
      expect(
          PaymentMethodIcon.brandColorFor(captured, 'other'), onSurface);
    });
  });

  group('PaymentMethodIcon widget', () {
    testWidgets('jazzcash renders the bundled logo, not the fallback',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: PaymentMethodIcon(type: 'jazzcash', size: 24),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
    });

    testWidgets('easypaisa renders the bundled logo, not the fallback',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: PaymentMethodIcon(type: 'easypaisa', size: 24),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
    });

    testWidgets('bank renders a bank icon and no image', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: PaymentMethodIcon(type: 'bank', size: 24),
      ));
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.account_balance_rounded), findsOneWidget);
    });

    testWidgets('unknown type renders the generic wallet icon',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: PaymentMethodIcon(type: 'nope', size: 24),
      ));
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.account_balance_wallet_rounded),
          findsOneWidget);
    });
  });

  group('PaymentAccountCard with a brand type', () {
    Future<void> pumpCard(WidgetTester tester, Widget card) async {
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: card),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('a JazzCash account shows the JazzCash logo',
        (tester) async {
      await pumpCard(
        tester,
        const PaymentAccountCard(
          methodTitle: 'JazzCash',
          accountTitle: 'Shop',
          accountNumber: '0300-1234567',
          type: 'jazzcash',
        ),
      );
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('JazzCash'), findsOneWidget);
      expect(find.text('0300-1234567'), findsOneWidget);
    });

    testWidgets('the legacy icon/brandColor API still renders',
        (tester) async {
      await pumpCard(
        tester,
        const PaymentAccountCard(
          methodTitle: 'Bank',
          accountTitle: 'Shop',
          accountNumber: 'PK00ABCD1234',
          brandColor: Colors.blue,
          icon: Icons.account_balance_rounded,
        ),
      );
      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.account_balance_rounded), findsOneWidget);
    });
  });
}
