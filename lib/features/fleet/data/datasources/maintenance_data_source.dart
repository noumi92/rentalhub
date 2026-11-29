import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/utils/shop_id_resolution.dart';
import '../../../finance/data/datasources/finance_account_data_source.dart';
import '../../../finance/data/datasources/finance_transfer_data_source.dart';
import '../../../finance/domain/entities/finance_account_entity.dart';
import '../../domain/entities/maintenance_record_entity.dart';
import '../../domain/entities/vehicle_entity.dart';

/// Stores vehicle maintenance records in Firestore (`vehicle_maintenance`),
/// updates the vehicle's odometer & next-oil-due fields, and posts any
/// maintenance cost (`costPkr > 0`) as an expense in `finance_transfers`
/// tagged with `vehicleId` so Owner Finance, Cash Closing, and Car P&L stay
/// automatically synchronized.
class MaintenanceDataSource {
  final FirebaseFirestore? _firestore;
  final FinanceTransferDataSource? _transfers;
  final FinanceAccountDataSource? _accounts;
  final List<MaintenanceRecordEntity> _inMemory = [];

  MaintenanceDataSource({
    FirebaseFirestore? firestore,
    FinanceTransferDataSource? transfers,
    FinanceAccountDataSource? accounts,
  })  : _firestore = firestore,
        _transfers = transfers,
        _accounts = accounts;

  FirebaseFirestore? get _resolvedFs {
    if (_firestore != null) return _firestore;
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  Future<List<MaintenanceRecordEntity>> getVehicleHistory(
    String vehicleId, {
    String? shopId,
  }) async {
    final fs = _resolvedFs;
    if (fs != null) {
      try {
        var query = fs
            .collection('vehicle_maintenance')
            .where('vehicleId', isEqualTo: vehicleId);
        if (shopId != null && shopId.isNotEmpty) {
          final ids = await candidateShopIds(fs, shopId);
          query = query.where('shopId', whereIn: ids);
        }
        final snap = await query.get();
        for (final doc in snap.docs) {
          final rec = _fromMap(doc.data(), doc.id);
          final idx = _inMemory.indexWhere((m) => m.recordId == rec.recordId);
          if (idx >= 0) {
            _inMemory[idx] = rec;
          } else {
            _inMemory.add(rec);
          }
        }
      } catch (_) {}
    }
    return _inMemory.where((r) => r.vehicleId == vehicleId).toList()
      ..sort((a, b) => b.serviceDate.compareTo(a.serviceDate));
  }

  Future<MaintenanceRecordEntity> logMaintenance({
    required VehicleEntity vehicle,
    required String taskType,
    String? customTitle,
    String? notes,
    required DateTime serviceDate,
    required int odometerKm,
    int? intervalKm,
    int costPkr = 0,
    String paymentMethod = 'cash',
    bool markInMaintenance = false,
  }) async {
    final fs = _resolvedFs;
    final resolvedShopId = await canonicalShopId(fs, vehicle.shopId);
    final now = DateTime.now();
    final recordId = 'MNT-${now.millisecondsSinceEpoch}';
    final nextDueKm =
        (intervalKm != null && intervalKm > 0) ? odometerKm + intervalKm : null;
    final title = (customTitle != null && customTitle.trim().isNotEmpty)
        ? customTitle.trim()
        : MaintenanceTaskTypes.labelFor(taskType);

    String? transferId;
    if (costPkr > 0) {
      transferId = await _postMaintenanceExpense(
        recordId: recordId,
        shopId: resolvedShopId,
        vehicleId: vehicle.vehicleId,
        title: title,
        odometerKm: odometerKm,
        notes: notes,
        costPkr: costPkr,
        paymentMethod: paymentMethod,
        serviceDate: serviceDate,
      );
    }

    final record = MaintenanceRecordEntity(
      recordId: recordId,
      shopId: resolvedShopId,
      vehicleId: vehicle.vehicleId,
      taskType: taskType,
      title: title,
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      serviceDate: serviceDate,
      odometerKm: odometerKm,
      intervalKm: intervalKm,
      nextDueKm: nextDueKm,
      costPkr: costPkr,
      paymentMethod: paymentMethod,
      transferId: transferId,
      createdAt: now,
    );
    _inMemory.insert(0, record);

    if (fs != null) {
      try {
        await fs
            .collection('vehicle_maintenance')
            .doc(recordId)
            .set(_toMap(record));
        final vehicleUpdates = <String, dynamic>{
          'lastMaintenanceAt': serviceDate.toIso8601String(),
          if (odometerKm > (vehicle.mileageKm ?? 0)) 'mileageKm': odometerKm,
          if (taskType == MaintenanceTaskTypes.oilChange && nextDueKm != null) ...{
            'lastOilChangeKm': odometerKm,
            'oilIntervalKm': intervalKm,
            'nextOilDueKm': nextDueKm,
          },
          if (markInMaintenance) 'status': 'maintenance',
        };
        if (vehicleUpdates.isNotEmpty) {
          await fs
              .collection('vehicles')
              .doc(vehicle.vehicleId)
              .set(vehicleUpdates, SetOptions(merge: true));
        }
      } catch (_) {}
    }

    return record;
  }

  Future<String?> _postMaintenanceExpense({
    required String recordId,
    required String shopId,
    required String vehicleId,
    required String title,
    required int odometerKm,
    String? notes,
    required int costPkr,
    required String paymentMethod,
    required DateTime serviceDate,
  }) async {
    final transferDs = _transfers ??
        (sl.isRegistered<FinanceTransferDataSource>()
            ? sl<FinanceTransferDataSource>()
            : null);
    final accountDs = _accounts ??
        (sl.isRegistered<FinanceAccountDataSource>()
            ? sl<FinanceAccountDataSource>()
            : null);
    if (transferDs == null || accountDs == null) return null;

    final accounts = await accountDs.getShopAccounts(shopId);
    final account = _resolveAccount(accounts, paymentMethod);
    if (account == null) return null;

    final transferId = 'MAINT-$recordId';
    final noteText =
        '$title at $odometerKm km${notes != null && notes.trim().isNotEmpty ? ' • ${notes.trim()}' : ''}';
    await transferDs.addTransfer(
      transferId: transferId,
      shopId: shopId,
      accountId: account.accountId,
      kind: 'expense',
      category: 'maintenance',
      amountPkr: costPkr,
      vehicleId: vehicleId,
      note: noteText,
      paymentMethod: paymentMethod,
      createdAt: serviceDate,
    );
    return transferId;
  }

  FinanceAccountEntity? _resolveAccount(
    List<FinanceAccountEntity> accounts,
    String method,
  ) {
    if (accounts.isEmpty) return null;
    final targetType = method == 'bank' ? 'bank_transfer' : method;
    for (final a in accounts) {
      if (a.type == targetType) return a;
    }
    for (final a in accounts) {
      if (a.isDefault) return a;
    }
    return accounts.first;
  }

  static Map<String, dynamic> _toMap(MaintenanceRecordEntity r) => {
        'recordId': r.recordId,
        'shopId': r.shopId,
        'vehicleId': r.vehicleId,
        'taskType': r.taskType,
        'title': r.title,
        if (r.notes != null) 'notes': r.notes,
        'serviceDate': r.serviceDate.toIso8601String(),
        'odometerKm': r.odometerKm,
        if (r.intervalKm != null) 'intervalKm': r.intervalKm,
        if (r.nextDueKm != null) 'nextDueKm': r.nextDueKm,
        'costPkr': r.costPkr,
        'paymentMethod': r.paymentMethod,
        if (r.transferId != null) 'transferId': r.transferId,
        'createdAt': r.createdAt.toIso8601String(),
      };

  static MaintenanceRecordEntity _fromMap(Map<String, dynamic> m, String id) {
    DateTime parseDate(dynamic raw) {
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      return DateTime.tryParse(raw?.toString() ?? '') ?? DateTime.now();
    }

    return MaintenanceRecordEntity(
      recordId: (m['recordId'] as String?) ?? id,
      shopId: (m['shopId'] as String?) ?? '',
      vehicleId: (m['vehicleId'] as String?) ?? '',
      taskType: (m['taskType'] as String?) ?? MaintenanceTaskTypes.generalRepair,
      title: (m['title'] as String?) ?? 'Maintenance',
      notes: m['notes'] as String?,
      serviceDate: parseDate(m['serviceDate']),
      odometerKm: (m['odometerKm'] as num?)?.toInt() ?? 0,
      intervalKm: (m['intervalKm'] as num?)?.toInt(),
      nextDueKm: (m['nextDueKm'] as num?)?.toInt(),
      costPkr: (m['costPkr'] as num?)?.toInt() ?? 0,
      paymentMethod: (m['paymentMethod'] as String?) ?? 'cash',
      transferId: m['transferId'] as String?,
      createdAt: parseDate(m['createdAt']),
    );
  }
}
