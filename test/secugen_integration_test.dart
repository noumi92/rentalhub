import 'package:flutter_test/flutter_test.dart';
import 'package:rentalhub/core/services/secugen_service.dart';
import 'package:rentalhub/features/customer/data/models/customer_model.dart';
import 'package:rentalhub/features/customer/domain/entities/customer_entity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CustomerModel thumbTemplateBase64 round-trip', () {
    test('persists and restores thumbTemplateBase64 cleanly', () {
      final entity = CustomerEntity(
        customerId: 'cust-3520212345671',
        shopId: 'shop_owner1',
        name: 'Ali Raza',
        phone: '03001234567',
        cnic: '35202-1234567-1',
        createdAt: DateTime(2026, 12, 5),
        thumbprintUrl: 'https://example.com/thumb.png',
        thumbTemplateBase64: 'Rk1SACAyMAAAAACoAAABAA==',
      );
      final model = CustomerModel.fromEntity(entity);
      final map = model.toMap();
      expect(map['thumbTemplateBase64'], 'Rk1SACAyMAAAAACoAAABAA==');

      final restored = CustomerModel.fromMap(map, entity.customerId);
      expect(restored.thumbTemplateBase64, 'Rk1SACAyMAAAAACoAAABAA==');
      expect(restored.thumbprintUrl, 'https://example.com/thumb.png');
    });

    test('omits thumbTemplateBase64 when null for backwards compatibility', () {
      final model = CustomerModel(
        customerId: 'cust-legacy',
        shopId: 'shop_owner1',
        name: 'Legacy User',
        phone: '03009876543',
        createdAt: DateTime(2025, 1, 1),
      );
      final map = model.toMap();
      expect(map.containsKey('thumbTemplateBase64'), isFalse);

      final restored = CustomerModel.fromMap(map, model.customerId);
      expect(restored.thumbTemplateBase64, isNull);
    });
  });

  group('SecuGenService graceful fallback without native channel', () {
    test('isDeviceConnected returns disconnected status instead of throwing', () async {
      final status = await SecuGenService.isDeviceConnected();
      expect(status.connected, isFalse);
      expect(status.hasPermission, isFalse);
    });

    test('matchTemplates returns matched=false, score=0 instead of throwing', () async {
      final match = await SecuGenService.matchTemplates('AAAA', 'AAAA');
      expect(match.matched, isFalse);
      expect(match.score, 0);
    });
  });
}
