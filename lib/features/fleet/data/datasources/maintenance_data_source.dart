import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/utils/shop_id_resolution.dart';
import '../../../finance/data/datasources/finance_account_data_source.dart';
import '../../../finance/data/datasources/finance_transfer_data_source.dart';
import '../../../finance/domain/entities/finance_account_entity.dart';
import '../../domain/entities/maintenance_record_entity.dart';
import '../../domain/entities/vehicle_entity.dart';
import 'fleet_remote_data_source.dart';

/// Stores vehicle maintenance records & work orders in Firestore
/// (`vehicle_maintenance`), updates vehicle odometer / oil-due / status
/// fields, supports calendar availability locking, and posts completed
/// maintenance expenses (`costPkr > 0`) to `finance_transfers` tagged with
/// `vehicleId` so Owner Finance, Cash Closing, and Car P&L stay synced.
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

  Future<List<MaintenanceRecordEntity>> getShopMaintenance(
    String shopId,
  ) async {
    final fs = _resolvedFs;
    if (fs != null && shopId.isNotEmpty) {
      try {
        final ids = await candidateShopIds(fs, shopId);
        final snap = await fs
            .collection('vehicle_maintenance')
            .where('shopId', whereIn: ids)
            .get();
        for (final doc in snap.docs) {
          _upsertMemory(_fromMap(doc.data(), doc.id));
        }
      } catch (_) {}
    }
    return _inMemory
        .where((r) => shopId.isEmpty || r.shopId == shopId)
        .toList()
      ..sort((a, b) => b.serviceDate.compareTo(a.serviceDate));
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
          _upsertMemory(_fromMap(doc.data(), doc.id));
        }
      } catch (_) {}
    }
    return _inMemory.where((r) => r.vehicleId == vehicleId).toList()
      ..sort((a, b) => b.serviceDate.compareTo(a.serviceDate));
  }

  /// Returns true when any active work order with `locksAvailability == true`
  /// overlaps `[start, end]`.
  Future<bool> hasOverlappingLock({
    required String shopId,
    required String vehicleId,
    required DateTime start,
    required DateTime end,
  }) async {
    final records = await getVehicleHistory(vehicleId, shopId: shopId);
    return records.any((r) => r.overlapsWindow(start, end));
  }

  Future<MaintenanceRecordEntity> logMaintenance({
    required VehicleEntity vehicle,
    required String taskType,
    String? customTitle,
    String category = MaintenanceCategory.preventive,
    String status = MaintenanceWorkOrderStatus.completed,
    String? notes,
    required DateTime serviceDate,
    DateTime? scheduledStart,
    DateTime? estimatedCompletion,
    required int odometerKm,
    int? intervalKm,
    int? intervalDays,
    String? vendorName,
    List<String> partsReplaced = const [],
    String? receiptUrl,
    bool locksAvailability = false,
    int costPkr = 0,
    String paymentMethod = 'cash',
    bool markInMaintenance = false,
  }) async {
    final fs = _resolvedFs;
    final resolvedShopId = await canonicalShopId(fs, vehicle.shopId);
    final now = DateTime.now();
    final recordId = 'MNT-${now.millisecondsSinceEpoch}';
    final isCompleted = status == MaintenanceWorkOrderStatus.completed;
    final nextDueKm =
        (intervalKm != null && intervalKm > 0) ? odometerKm + intervalKm : null;
    final nextDueDate = (intervalDays != null && intervalDays > 0)
        ? serviceDate.add(Duration(days: intervalDays))
        : null;
    final title = (customTitle != null && customTitle.trim().isNotEmpty)
        ? customTitle.trim()
        : MaintenanceTaskTypes.labelFor(taskType);

    String? transferId;
    if (isCompleted && costPkr > 0) {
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

    final shouldMarkMaint = markInMaintenance ||
        (locksAvailability && status == MaintenanceWorkOrderStatus.inProgress);

    final record = MaintenanceRecordEntity(
      recordId: recordId,
      shopId: resolvedShopId,
      vehicleId: vehicle.vehicleId,
      taskType: taskType,
      title: title,
      category: category,
      status: status,
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      serviceDate: serviceDate,
      scheduledStart: scheduledStart,
      estimatedCompletion: estimatedCompletion,
      completedAt: isCompleted ? now : null,
      odometerKm: odometerKm,
      intervalKm: intervalKm,
      nextDueKm: nextDueKm,
      intervalDays: intervalDays,
      nextDueDate: nextDueDate,
      vendorName: vendorName?.trim().isEmpty == true ? null : vendorName?.trim(),
      partsReplaced: partsReplaced
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      receiptUrl: receiptUrl,
      locksAvailability: locksAvailability,
      costPkr: costPkr,
      paymentMethod: paymentMethod,
      transferId: transferId,
      createdAt: now,
    );
    _upsertMemory(record);

    if (fs != null) {
      try {
        await fs
            .collection('vehicle_maintenance')
            .doc(recordId)
            .set(_toMap(record));
        final vehicleUpdates = <String, dynamic>{
          if (isCompleted) 'lastMaintenanceAt': serviceDate.toIso8601String(),
          if (odometerKm > (vehicle.mileageKm ?? 0)) 'mileageKm': odometerKm,
          if (isCompleted &&
              taskType == MaintenanceTaskTypes.oilChange &&
              nextDueKm != null) ...{
            'lastOilChangeKm': odometerKm,
            'oilIntervalKm': intervalKm,
            'nextOilDueKm': nextDueKm,
          },
          if (shouldMarkMaint) 'status': 'maintenance',
        };
        if (vehicleUpdates.isNotEmpty) {
          await fs
              .collection('vehicles')
              .doc(vehicle.vehicleId)
              .set(vehicleUpdates, SetOptions(merge: true));
        }
      } catch (_) {}
    }

    if (shouldMarkMaint && sl.isRegistered<FleetRemoteDataSource>()) {
      try {
        await sl<FleetRemoteDataSource>().updateVehicleStatus(
          vehicleId: vehicle.vehicleId,
          status: 'maintenance',
        );
      } catch (_) {}
    }

    return record;
  }

  /// Marks an open work order (`scheduled` / `in_progress`) as `completed`,
  /// posts any unposted expense to Finance/Car P&L, updates vehicle oil/odometer
  /// fields, and optionally restores `status` to `'available'` if no other
  /// active maintenance lock remains.
  Future<MaintenanceRecordEntity> completeWorkOrder({
    required MaintenanceRecordEntity record,
    required VehicleEntity vehicle,
    int? finalCostPkr,
    int? odometerKm,
    String? paymentMethod,
    String? receiptUrl,
    bool restoreAvailable = true,
  }) async {
    final now = DateTime.now();
    final odo = odometerKm ?? record.odometerKm;
    final cost = finalCostPkr ?? record.costPkr;
    final method = paymentMethod ?? record.paymentMethod;
    final nextDueKm = (record.intervalKm != null && record.intervalKm! > 0)
        ? odo + record.intervalKm!
        : record.nextDueKm;
    final nextDueDate =
        (record.intervalDays != null && record.intervalDays! > 0)
            ? now.add(Duration(days: record.intervalDays!))
            : record.nextDueDate;

    String? transferId = record.transferId;
    if (transferId == null && cost > 0) {
      transferId = await _postMaintenanceExpense(
        recordId: record.recordId,
        shopId: record.shopId,
        vehicleId: record.vehicleId,
        title: record.title,
        odometerKm: odo,
        notes: record.notes,
        costPkr: cost,
        paymentMethod: method,
        serviceDate: now,
      );
    }

    final updated = record.copyWith(
      status: MaintenanceWorkOrderStatus.completed,
      completedAt: now,
      serviceDate: now,
      odometerKm: odo,
      nextDueKm: nextDueKm,
      nextDueDate: nextDueDate,
      costPkr: cost,
      paymentMethod: method,
      receiptUrl: receiptUrl ?? record.receiptUrl,
      transferId: transferId,
    );
    _upsertMemory(updated);

    final otherActiveLocks = _inMemory.any((r) =>
        r.vehicleId == vehicle.vehicleId &&
        r.recordId != record.recordId &&
        r.isActiveLock &&
        r.status == MaintenanceWorkOrderStatus.inProgress);

    final fs = _resolvedFs;
    if (fs != null) {
      try {
        await fs
            .collection('vehicle_maintenance')
            .doc(updated.recordId)
            .set(_toMap(updated), SetOptions(merge: true));
        final vehicleUpdates = <String, dynamic>{
          'lastMaintenanceAt': now.toIso8601String(),
          if (odo > (vehicle.mileageKm ?? 0)) 'mileageKm': odo,
          if (record.taskType == MaintenanceTaskTypes.oilChange &&
              nextDueKm != null) ...{
            'lastOilChangeKm': odo,
            'oilIntervalKm': record.intervalKm,
            'nextOilDueKm': nextDueKm,
          },
          if (restoreAvailable && !otherActiveLocks && vehicle.status == 'maintenance')
            'status': 'available',
        };
        await fs
            .collection('vehicles')
            .doc(vehicle.vehicleId)
            .set(vehicleUpdates, SetOptions(merge: true));
      } catch (_) {}
    }

    if (restoreAvailable &&
        !otherActiveLocks &&
        vehicle.status == 'maintenance' &&
        sl.isRegistered<FleetRemoteDataSource>()) {
      try {
        await sl<FleetRemoteDataSource>().updateVehicleStatus(
          vehicleId: vehicle.vehicleId,
          status: 'available',
        );
      } catch (_) {}
    }

    return updated;
  }

  Future<MaintenanceRecordEntity?> cancelWorkOrder(String recordId) async {
    final idx = _inMemory.indexWhere((r) => r.recordId == recordId);
    MaintenanceRecordEntity? updated;
    if (idx >= 0) {
      updated =
          _inMemory[idx].copyWith(status: MaintenanceWorkOrderStatus.cancelled);
      _inMemory[idx] = updated;
    }
    final fs = _resolvedFs;
    if (fs != null) {
      try {
        await fs.collection('vehicle_maintenance').doc(recordId).set(
          {'status': MaintenanceWorkOrderStatus.cancelled},
          SetOptions(merge: true),
        );
      } catch (_) {}
    }
    return updated;
  }

  void _upsertMemory(MaintenanceRecordEntity rec) {
    final idx = _inMemory.indexWhere((m) => m.recordId == rec.recordId);
    if (idx >= 0) {
      _inMemory[idx] = rec;
    } else {
      _inMemory.insert(0, rec);
    }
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
        'category': r.category,
        'status': r.status,
        if (r.notes != null) 'notes': r.notes,
        'serviceDate': r.serviceDate.toIso8601String(),
        if (r.scheduledStart != null)
          'scheduledStart': r.scheduledStart!.toIso8601String(),
        if (r.estimatedCompletion != null)
          'estimatedCompletion': r.estimatedCompletion!.toIso8601String(),
        if (r.completedAt != null)
          'completedAt': r.completedAt!.toIso8601String(),
        'odometerKm': r.odometerKm,
        if (r.intervalKm != null) 'intervalKm': r.intervalKm,
        if (r.nextDueKm != null) 'nextDueKm': r.nextDueKm,
        if (r.intervalDays != null) 'intervalDays': r.intervalDays,
        if (r.nextDueDate != null)
          'nextDueDate': r.nextDueDate!.toIso8601String(),
        if (r.vendorName != null) 'vendorName': r.vendorName,
        if (r.partsReplaced.isNotEmpty) 'partsReplaced': r.partsReplaced,
        if (r.receiptUrl != null) 'receiptUrl': r.receiptUrl,
        'locksAvailability': r.locksAvailability,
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

    DateTime? parseOptDate(dynamic raw) {
      if (raw == null) return null;
      if (raw is Timestamp) return raw.toDate();
      if (raw is DateTime) return raw;
      return DateTime.tryParse(raw.toString());
    }

    return MaintenanceRecordEntity(
      recordId: (m['recordId'] as String?) ?? id,
      shopId: (m['shopId'] as String?) ?? '',
      vehicleId: (m['vehicleId'] as String?) ?? '',
      taskType: (m['taskType'] as String?) ?? MaintenanceTaskTypes.generalRepair,
      title: (m['title'] as String?) ?? 'Maintenance',
      category: (m['category'] as String?) ?? MaintenanceCategory.preventive,
      status: (m['status'] as String?) ?? MaintenanceWorkOrderStatus.completed,
      notes: m['notes'] as String?,
      serviceDate: parseDate(m['serviceDate']),
      scheduledStart: parseOptDate(m['scheduledStart']),
      estimatedCompletion: parseOptDate(m['estimatedCompletion']),
      completedAt: parseOptDate(m['completedAt']),
      odometerKm: (m['odometerKm'] as num?)?.toInt() ?? 0,
      intervalKm: (m['intervalKm'] as num?)?.toInt(),
      nextDueKm: (m['nextDueKm'] as num?)?.toInt(),
      intervalDays: (m['intervalDays'] as num?)?.toInt(),
      nextDueDate: parseOptDate(m['nextDueDate']),
      vendorName: m['vendorName'] as String?,
      partsReplaced: (m['partsReplaced'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      receiptUrl: m['receiptUrl'] as String?,
      locksAvailability: (m['locksAvailability'] as bool?) ?? false,
      costPkr: (m['costPkr'] as num?)?.toInt() ?? 0,
      paymentMethod: (m['paymentMethod'] as String?) ?? 'cash',
      transferId: m['transferId'] as String?,
      createdAt: parseDate(m['createdAt']),
    );
  }
}
