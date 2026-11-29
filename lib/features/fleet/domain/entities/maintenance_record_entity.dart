import 'package:equatable/equatable.dart';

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
}

enum OilDueSeverity { none, ok, dueSoon, overdue }

class OilDueStatus {
  final OilDueSeverity severity;
  final int? remainingKm;

  const OilDueStatus(this.severity, [this.remainingKm]);

  static const int dueSoonThresholdKm = 500;

  static OilDueStatus evaluate({int? currentMileageKm, int? nextOilDueKm}) {
    if (nextOilDueKm == null || nextOilDueKm <= 0) {
      return const OilDueStatus(OilDueSeverity.none);
    }
    final current = currentMileageKm ?? 0;
    final remaining = nextOilDueKm - current;
    if (remaining <= 0) {
      return OilDueStatus(OilDueSeverity.overdue, remaining);
    }
    if (remaining <= dueSoonThresholdKm) {
      return OilDueStatus(OilDueSeverity.dueSoon, remaining);
    }
    return OilDueStatus(OilDueSeverity.ok, remaining);
  }
}

class MaintenanceRecordEntity extends Equatable {
  final String recordId;
  final String shopId;
  final String vehicleId;
  final String taskType;
  final String title;
  final String? notes;
  final DateTime serviceDate;
  final int odometerKm;
  final int? intervalKm;
  final int? nextDueKm;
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
    this.notes,
    required this.serviceDate,
    required this.odometerKm,
    this.intervalKm,
    this.nextDueKm,
    this.costPkr = 0,
    this.paymentMethod = 'cash',
    this.transferId,
    required this.createdAt,
  });

  @override
  List<Object?> get props => [
        recordId,
        shopId,
        vehicleId,
        taskType,
        title,
        notes,
        serviceDate,
        odometerKm,
        intervalKm,
        nextDueKm,
        costPkr,
        paymentMethod,
        transferId,
        createdAt,
      ];
}
