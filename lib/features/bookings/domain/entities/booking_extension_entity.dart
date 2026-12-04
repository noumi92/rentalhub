import 'package:equatable/equatable.dart';

/// Represents a booking extension request or applied extension on an
/// active rental (both Online and Walk-In bookings).
///
/// [mode] is `'hours'`, `'days'`, or `'package'`.
/// [status] is `'pending'`, `'approved'`, or `'rejected'`.
/// [requestedBy] is `'customer'` or `'owner'`.
class BookingExtensionEntity extends Equatable {
  final String mode;
  final int quantity;
  final String? packageLabel;
  final int addedHours;
  final DateTime newReturnTime;
  final int extraAmountPkr;
  final String status;
  final String requestedBy;
  final String? note;
  final DateTime createdAt;
  final DateTime? decidedAt;

  const BookingExtensionEntity({
    required this.mode,
    required this.quantity,
    this.packageLabel,
    required this.addedHours,
    required this.newReturnTime,
    required this.extraAmountPkr,
    this.status = 'pending',
    required this.requestedBy,
    this.note,
    required this.createdAt,
    this.decidedAt,
  });

  String get summaryLabel {
    if (mode == 'package' && packageLabel != null && packageLabel!.isNotEmpty) {
      return '$packageLabel package (+${addedHours}h)';
    }
    if (mode == 'days') {
      return '+$quantity ${quantity == 1 ? 'day' : 'days'}';
    }
    return '+$quantity ${quantity == 1 ? 'hour' : 'hours'}';
  }

  BookingExtensionEntity copyWith({
    int? extraAmountPkr,
    String? status,
    String? note,
    DateTime? decidedAt,
  }) {
    return BookingExtensionEntity(
      mode: mode,
      quantity: quantity,
      packageLabel: packageLabel,
      addedHours: addedHours,
      newReturnTime: newReturnTime,
      extraAmountPkr: extraAmountPkr ?? this.extraAmountPkr,
      status: status ?? this.status,
      requestedBy: requestedBy,
      note: note ?? this.note,
      createdAt: createdAt,
      decidedAt: decidedAt ?? this.decidedAt,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'mode': mode,
        'quantity': quantity,
        if (packageLabel != null) 'packageLabel': packageLabel,
        'addedHours': addedHours,
        'newReturnTime': newReturnTime.toIso8601String(),
        'extraAmountPkr': extraAmountPkr,
        'status': status,
        'requestedBy': requestedBy,
        if (note != null && note!.isNotEmpty) 'note': note,
        'createdAt': createdAt.toIso8601String(),
        if (decidedAt != null) 'decidedAt': decidedAt!.toIso8601String(),
      };

  static BookingExtensionEntity? fromMap(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    DateTime parseDt(dynamic v, DateTime fallback) {
      if (v is DateTime) return v;
      if (v is String) return DateTime.tryParse(v) ?? fallback;
      try {
        // Firestore Timestamp support without importing cloud_firestore here.
        final dt = (v as dynamic).toDate();
        if (dt is DateTime) return dt;
      } catch (_) {}
      return fallback;
    }

    final now = DateTime.now();
    return BookingExtensionEntity(
      mode: (map['mode'] as String?) ?? 'hours',
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
      packageLabel: map['packageLabel'] as String?,
      addedHours: (map['addedHours'] as num?)?.toInt() ?? 1,
      newReturnTime: parseDt(map['newReturnTime'], now),
      extraAmountPkr: (map['extraAmountPkr'] as num?)?.toInt() ?? 0,
      status: (map['status'] as String?) ?? 'pending',
      requestedBy: (map['requestedBy'] as String?) ?? 'customer',
      note: map['note'] as String?,
      createdAt: parseDt(map['createdAt'], now),
      decidedAt:
          map['decidedAt'] != null ? parseDt(map['decidedAt'], now) : null,
    );
  }

  @override
  List<Object?> get props => [
        mode,
        quantity,
        packageLabel,
        addedHours,
        newReturnTime,
        extraAmountPkr,
        status,
        requestedBy,
        note,
        createdAt,
        decidedAt,
      ];
}
