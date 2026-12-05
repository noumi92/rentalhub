import 'package:equatable/equatable.dart';

import 'vehicle_entity.dart';

/// Standard scheduled maintenance task types.
class MaintenanceTaskTypes {
  static const oilChange = 'oil_change';
  static const tuning = 'tuning';
  static const brakes = 'brakes';
  static const tyres = 'tyres';
  static const acService = 'ac_service';
  static const battery = 'battery';
  static const generalRepair = 'general_repair';

  static const all = <String>[
    oilChange,
    tuning,
    brakes,
    tyres,
    acService,
    battery,
    generalRepair,
  ];

  static String labelFor(String type) {
    switch (type) {
      case oilChange:
        return 'Oil Change';
      case tuning:
        return 'Engine Tuning';
      case brakes:
        return 'Brake Service';
      case tyres:
        return 'Tyres / Alignment';
      case acService:
        return 'AC Service';
      case battery:
        return 'Battery';
      default:
        return 'General Repair';
    }
  }

  static int? defaultIntervalKm(String type) {
    switch (type) {
      case oilChange:
        return 5000;
      case tuning:
        return 10000;
      case brakes:
        return 15000;
      case tyres:
        return 20000;
      default:
        return null;
    }
  }
}

class MaintenanceCategory {
  static const preventive = 'preventive';
  static const repair = 'repair';
  static const accidentDamage = 'accident_damage';
  static const complianceRenewal = 'compliance_renewal';

  static const all = <String>[
    preventive,
    repair,
    accidentDamage,
    complianceRenewal,
  ];

  static String labelFor(String category) {
    switch (category) {
      case repair:
        return 'Repair';
      case accidentDamage:
        return 'Accident / Damage';
      case complianceRenewal:
        return 'Compliance Renewal';
      default:
        return 'Preventive';
    }
  }
}

class MaintenanceWorkOrderStatus {
  static const scheduled = 'scheduled';
  static const inProgress = 'in_progress';
  static const completed = 'completed';
  static const cancelled = 'cancelled';

  static String labelFor(String status) {
    switch (status) {
      case scheduled:
        return 'Scheduled';
      case inProgress:
        return 'In Progress';
      case cancelled:
        return 'Cancelled';
      default:
        return 'Completed';
    }
  }
}

enum OilDueSeverity { none, ok, dueSoon, overdue }

class OilDueStatus {
  final OilDueSeverity severity;
  final int? remainingKm;
  final int? remainingDays;

  const OilDueStatus(this.severity, [this.remainingKm, this.remainingDays]);

  static const int dueSoonThresholdKm = 500;
  static const int dueSoonThresholdDays = 14;

  static OilDueStatus evaluate({
    int? currentMileageKm,
    int? nextOilDueKm,
    DateTime? nextDueDate,
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    int? remKm;
    int? remDays;
    OilDueSeverity kmSev = OilDueSeverity.none;
    OilDueSeverity daySev = OilDueSeverity.none;

    if (nextOilDueKm != null && nextOilDueKm > 0) {
      final current = currentMileageKm ?? 0;
      remKm = nextOilDueKm - current;
      if (remKm <= 0) {
        kmSev = OilDueSeverity.overdue;
      } else if (remKm <= dueSoonThresholdKm) {
        kmSev = OilDueSeverity.dueSoon;
      } else {
        kmSev = OilDueSeverity.ok;
      }
    }

    if (nextDueDate != null) {
      remDays = nextDueDate.difference(clock).inDays;
      if (remDays < 0) {
        daySev = OilDueSeverity.overdue;
      } else if (remDays <= dueSoonThresholdDays) {
        daySev = OilDueSeverity.dueSoon;
      } else {
        daySev = OilDueSeverity.ok;
      }
    }

    final worst = _maxSeverity(kmSev, daySev);
    return OilDueStatus(worst, remKm, remDays);
  }

  static OilDueStatus evaluateExpiry(DateTime? expiryDate, {DateTime? now}) {
    if (expiryDate == null) return const OilDueStatus(OilDueSeverity.none);
    final remDays = expiryDate.difference(now ?? DateTime.now()).inDays;
    if (remDays < 0) {
      return OilDueStatus(OilDueSeverity.overdue, null, remDays);
    }
    if (remDays <= dueSoonThresholdDays) {
      return OilDueStatus(OilDueSeverity.dueSoon, null, remDays);
    }
    return OilDueStatus(OilDueSeverity.ok, null, remDays);
  }

  static OilDueSeverity _maxSeverity(OilDueSeverity a, OilDueSeverity b) {
    const order = {
      OilDueSeverity.none: 0,
      OilDueSeverity.ok: 1,
      OilDueSeverity.dueSoon: 2,
      OilDueSeverity.overdue: 3,
    };
    return (order[a]! >= order[b]!) ? a : b;
  }
}

/// Aggregated schedule & compliance health for one vehicle.
class VehicleHealthSummary {
  final OilDueSeverity overallSeverity;
  final List<String> alerts;
  final int activeWorkOrders;

  const VehicleHealthSummary({
    required this.overallSeverity,
    required this.alerts,
    required this.activeWorkOrders,
  });

  bool get hasAlerts => alerts.isNotEmpty;

  static VehicleHealthSummary evaluate(
    VehicleEntity vehicle, {
    List<MaintenanceRecordEntity> records = const [],
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    var worst = OilDueSeverity.ok;
    final alerts = <String>[];

    void bump(OilDueSeverity s, String? msg) {
      worst = OilDueStatus._maxSeverity(worst, s);
      if (msg != null &&
          (s == OilDueSeverity.dueSoon || s == OilDueSeverity.overdue)) {
        alerts.add(msg);
      }
    }

    // 1. Oil change from vehicle fields
    final oil = OilDueStatus.evaluate(
      currentMileageKm: vehicle.mileageKm,
      nextOilDueKm: vehicle.nextOilDueKm,
      now: clock,
    );
    if (oil.severity == OilDueSeverity.overdue) {
      bump(oil.severity, 'Oil change overdue by ${(oil.remainingKm ?? 0).abs()} km');
    } else if (oil.severity == OilDueSeverity.dueSoon) {
      bump(oil.severity, 'Oil change due in ${oil.remainingKm ?? 0} km');
    }

    // 2. Latest completed schedule per taskType (excluding oil already covered unless date-due)
    final latestByType = <String, MaintenanceRecordEntity>{};
    for (final r in records) {
      if (r.status != MaintenanceWorkOrderStatus.completed) continue;
      if (r.nextDueKm == null && r.nextDueDate == null) continue;
      final prev = latestByType[r.taskType];
      if (prev == null || r.serviceDate.isAfter(prev.serviceDate)) {
        latestByType[r.taskType] = r;
      }
    }
    for (final entry in latestByType.entries) {
      if (entry.key == MaintenanceTaskTypes.oilChange &&
          vehicle.nextOilDueKm != null &&
          entry.value.nextDueDate == null) {
        continue;
      }
      final st = OilDueStatus.evaluate(
        currentMileageKm: vehicle.mileageKm,
        nextOilDueKm: entry.value.nextDueKm,
        nextDueDate: entry.value.nextDueDate,
        now: clock,
      );
      final label = MaintenanceTaskTypes.labelFor(entry.key);
      if (st.severity == OilDueSeverity.overdue) {
        bump(st.severity, '$label overdue');
      } else if (st.severity == OilDueSeverity.dueSoon) {
        bump(st.severity, '$label due soon');
      }
    }

    // 3. Compliance document expiries
    void checkDoc(String name, DateTime? expiry) {
      final st = OilDueStatus.evaluateExpiry(expiry, now: clock);
      if (st.severity == OilDueSeverity.overdue) {
        bump(st.severity, '$name expired');
      } else if (st.severity == OilDueSeverity.dueSoon) {
        bump(st.severity, '$name expires in ${st.remainingDays ?? 0}d');
      }
    }

    checkDoc('Insurance', vehicle.insuranceExpiryDate);
    checkDoc('Token Tax', vehicle.tokenTaxExpiryDate);
    checkDoc('Fitness Cert', vehicle.fitnessCertExpiryDate);

    final activeCount = records
        .where((r) =>
            r.status == MaintenanceWorkOrderStatus.scheduled ||
            r.status == MaintenanceWorkOrderStatus.inProgress)
        .length;

    return VehicleHealthSummary(
      overallSeverity: worst,
      alerts: alerts,
      activeWorkOrders: activeCount,
    );
  }
}

class MaintenanceRecordEntity extends Equatable {
  final String recordId;
  final String shopId;
  final String vehicleId;
  final String taskType;
  final String title;
  final String category;
  final String status;
  final String? notes;
  final DateTime serviceDate;
  final DateTime? scheduledStart;
  final DateTime? estimatedCompletion;
  final DateTime? completedAt;
  final int odometerKm;
  final int? intervalKm;
  final int? nextDueKm;
  final int? intervalDays;
  final DateTime? nextDueDate;
  final String? vendorName;
  final List<String> partsReplaced;
  final String? receiptUrl;
  final bool locksAvailability;
  final int costPkr;
  final String paymentMethod;
  final String? transferId;
  final DateTime createdAt;

  const MaintenanceRecordEntity({
    required this.recordId,
    required this.shopId,
    required this.vehicleId,
    required this.taskType,
    required this.title,
    this.category = MaintenanceCategory.preventive,
    this.status = MaintenanceWorkOrderStatus.completed,
    this.notes,
    required this.serviceDate,
    this.scheduledStart,
    this.estimatedCompletion,
    this.completedAt,
    required this.odometerKm,
    this.intervalKm,
    this.nextDueKm,
    this.intervalDays,
    this.nextDueDate,
    this.vendorName,
    this.partsReplaced = const [],
    this.receiptUrl,
    this.locksAvailability = false,
    this.costPkr = 0,
    this.paymentMethod = 'cash',
    this.transferId,
    required this.createdAt,
  });

  bool get isActiveLock =>
      locksAvailability &&
      (status == MaintenanceWorkOrderStatus.scheduled ||
          status == MaintenanceWorkOrderStatus.inProgress);

  bool overlapsWindow(DateTime start, DateTime end) {
    if (!isActiveLock) return false;
    final wStart = scheduledStart ?? serviceDate;
    final wEnd = estimatedCompletion ?? wStart.add(const Duration(hours: 24));
    return start.isBefore(wEnd) && end.isAfter(wStart);
  }

  MaintenanceRecordEntity copyWith({
    String? title,
    String? category,
    String? status,
    String? notes,
    DateTime? serviceDate,
    DateTime? scheduledStart,
    DateTime? estimatedCompletion,
    DateTime? completedAt,
    int? odometerKm,
    int? intervalKm,
    int? nextDueKm,
    int? intervalDays,
    DateTime? nextDueDate,
    String? vendorName,
    List<String>? partsReplaced,
    String? receiptUrl,
    bool? locksAvailability,
    int? costPkr,
    String? paymentMethod,
    String? transferId,
  }) {
    return MaintenanceRecordEntity(
      recordId: recordId,
      shopId: shopId,
      vehicleId: vehicleId,
      taskType: taskType,
      title: title ?? this.title,
      category: category ?? this.category,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      serviceDate: serviceDate ?? this.serviceDate,
      scheduledStart: scheduledStart ?? this.scheduledStart,
      estimatedCompletion: estimatedCompletion ?? this.estimatedCompletion,
      completedAt: completedAt ?? this.completedAt,
      odometerKm: odometerKm ?? this.odometerKm,
      intervalKm: intervalKm ?? this.intervalKm,
      nextDueKm: nextDueKm ?? this.nextDueKm,
      intervalDays: intervalDays ?? this.intervalDays,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      vendorName: vendorName ?? this.vendorName,
      partsReplaced: partsReplaced ?? this.partsReplaced,
      receiptUrl: receiptUrl ?? this.receiptUrl,
      locksAvailability: locksAvailability ?? this.locksAvailability,
      costPkr: costPkr ?? this.costPkr,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      transferId: transferId ?? this.transferId,
      createdAt: createdAt,
    );
  }

  @override
  List<Object?> get props => [
        recordId,
        shopId,
        vehicleId,
        taskType,
        title,
        category,
        status,
        notes,
        serviceDate,
        scheduledStart,
        estimatedCompletion,
        completedAt,
        odometerKm,
        intervalKm,
        nextDueKm,
        intervalDays,
        nextDueDate,
        vendorName,
        partsReplaced,
        receiptUrl,
        locksAvailability,
        costPkr,
        paymentMethod,
        transferId,
        createdAt,
      ];
}
