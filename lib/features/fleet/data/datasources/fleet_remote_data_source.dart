import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../core/data/offline_sync_queue.dart';
import '../../../../core/di/injection_container.dart';
import '../../../admin/data/repositories/platform_settings_repository.dart';
import '../../../notifications/data/datasources/notification_data_source.dart';
import '../../domain/entities/vehicle_entity.dart';
import '../models/vehicle_model.dart';

class FleetRemoteDataSource {
  final FirebaseFirestore? _firestore;

  /// Phase B (B1/B3): the persisted pending-write store. When set,
  /// a failed Firestore write is queued instead of dying in memory.
  final OfflineSyncQueue? syncQueue;

  /// Unverified cars (2026-12-03): the customer discovery paths
  /// read `displayUnverifiedCars` through this repository (default
  /// ON, fail-open). Tests inject one bound to a fake Firestore.
  final PlatformSettingsRepository? platformSettings;

  final Map<String, String> _shopTiers = {
    'shop-basic': 'basic',
    'shop-1': 'pro',
  };

  final List<VehicleModel> _inMemoryVehicles = [
    const VehicleModel(
      vehicleId: 'v1',
      shopId: 'shop-basic',
      make: 'Honda',
      model: 'Civic Oriel',
      year: 2021,
      plateNumber: 'LEA-4820',
      rates: VehicleRatesModel(
        hourly1: 1500,
        hourly3: 3500,
        hourly6: 6000,
        daily24: 9000,
      ),
    ),
    const VehicleModel(
      vehicleId: 'v2',
      shopId: 'shop-basic',
      make: 'Toyota',
      model: 'Corolla Grande',
      year: 2022,
      plateNumber: 'ICT-9912',
      rates: VehicleRatesModel(
        hourly1: 1400,
        hourly3: 3200,
        hourly6: 5500,
        daily24: 8500,
      ),
    ),
    const VehicleModel(
      vehicleId: 'v3',
      shopId: 'shop-basic',
      make: 'Suzuki',
      model: 'Alto VXL',
      year: 2023,
      plateNumber: 'LHR-1029',
      rates: VehicleRatesModel(
        hourly1: 800,
        hourly3: 1800,
        hourly6: 2800,
        daily24: 3500,
      ),
    ),
  ];

  FleetRemoteDataSource({
    FirebaseFirestore? firestore,
    this.syncQueue,
    this.platformSettings,
  }) : _firestore = firestore;

  /// Phase B (B1/B4): one write path for vehicle docs — merge-set +
  /// server timestamp; on failure the write is queued (persisted)
  /// instead of dying in memory. Returns true when the server
  /// confirmed the write.
  Future<bool> _writeVehicleDoc(
    String vehicleId,
    Map<String, dynamic> data,
  ) async {
    final fs = _resolvedFirestore;
    if (fs == null) return false;
    try {
      await fs.collection('vehicles').doc(vehicleId).set(
        {...data, 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _queueVehicleWrite(
    String vehicleId,
    Map<String, dynamic> fields,
  ) async {
    final queue = syncQueue;
    if (queue == null) return;
    await queue.enqueue(
      kind: 'firestore_set',
      entityId: vehicleId,
      payload: {
        'collection': 'vehicles',
        'docId': vehicleId,
        'fields': fields,
      },
    );
  }

  FirebaseFirestore? get _resolvedFirestore {
    if (_firestore != null) return _firestore;
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  /// Shop-id resolution caches. The owner app and the customer app
  /// disagree about what a shop's id is (see below); the lookups are
  /// small but they run on every fleet load, so the mapping is cached
  /// for the life of this data source (a lazy singleton).
  final Map<String, List<String>> _candidateShopIdsCache = {};
  final Map<String, String> _canonicalShopIdCache = {};

  /// Shop-id mismatch (2026-11-11): the owner app writes vehicles with
  /// `shopId` = the signed-in owner's UID (`currentShopId()`), while the
  /// customer app reads vehicles by shop DOCUMENT id. They only match
  /// for the legacy shop whose doc id IS the bare UID. A shop's vehicles
  /// can therefore carry either id, so reads must match both: the
  /// argument itself, the `owner_id` of the shop doc with that id (cars
  /// written under the UID by old app versions), and the doc id of the
  /// shop whose `owner_id` is the argument (owner-side callers pass the
  /// UID). Every lookup fails soft to the argument alone, so an
  /// unreachable Firestore behaves exactly as before.
  Future<List<String>> _candidateShopIds(String shopId) async {
    final cached = _candidateShopIdsCache[shopId];
    if (cached != null) return cached;
    final ids = <String>{shopId};
    final fs = _resolvedFirestore;
    if (fs != null) {
      try {
        final doc = await fs.collection('shops').doc(shopId).get();
        final ownerId = doc.data()?['owner_id'] as String?;
        if (ownerId != null && ownerId.isNotEmpty) ids.add(ownerId);
      } catch (_) {}
      try {
        final owned = await fs
            .collection('shops')
            .where('owner_id', isEqualTo: shopId)
            .limit(1)
            .get();
        if (owned.docs.isNotEmpty) ids.add(owned.docs.first.id);
      } catch (_) {}
    }
    final result = ids.toList();
    _candidateShopIdsCache[shopId] = result;
    return result;
  }

  /// The shop DOCUMENT id a new vehicle for this shop must carry: the
  /// doc id of the shop owned by this UID, or the argument itself when
  /// no such shop exists (the legacy shop, whose doc id IS the UID).
  Future<String> _canonicalShopId(String shopId) async {
    final cached = _canonicalShopIdCache[shopId];
    if (cached != null) return cached;
    var result = shopId;
    final fs = _resolvedFirestore;
    if (fs != null) {
      try {
        final owned = await fs
            .collection('shops')
            .where('owner_id', isEqualTo: shopId)
            .limit(1)
            .get();
        if (owned.docs.isNotEmpty) result = owned.docs.first.id;
      } catch (_) {}
    }
    _canonicalShopIdCache[shopId] = result;
    return result;
  }

  Future<int> getActiveVehicleCount(String shopId) async {
    final ids = await _candidateShopIds(shopId);
    final fs = _resolvedFirestore;
    if (fs != null) {
      try {
        final snap = await fs
            .collection('vehicles')
            .where('shopId', whereIn: ids)
            .get();
        if (snap.docs.isNotEmpty) return snap.docs.length;
      } catch (_) {}
    }
    return _inMemoryVehicles.where((v) => ids.contains(v.shopId)).length;
  }

  Future<String> getShopSubscriptionTier(String shopId) async {
    final fs = _resolvedFirestore;
    if (fs != null) {
      try {
        final doc = await fs.collection('shops').doc(shopId).get();
        if (doc.exists && doc.data() != null) {
          return (doc.data()!['subscriptionTier'] as String?) ?? 'basic';
        }
      } catch (_) {}
    }
    return _shopTiers[shopId] ?? 'basic';
  }

  /// Raw `vehicles` docs for a shop (Firestore), or null when
  /// Firestore is unreachable or the shop has no vehicle docs —
  /// callers fall back to the in-memory sample fleet then, exactly
  /// as [getShopVehicles] did before this helper existed.
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>?>
      _shopVehicleDocs(String shopId) async {
    final ids = await _candidateShopIds(shopId);
    final fs = _resolvedFirestore;
    if (fs == null) return null;
    try {
      final snap = await fs
          .collection('vehicles')
          .where('shopId', whereIn: ids)
          .get();
      if (snap.docs.isEmpty) return null;
      return snap.docs;
    } catch (_) {
      return null;
    }
  }

  Future<List<VehicleEntity>> getShopVehicles(String shopId) async {
    final docs = await _shopVehicleDocs(shopId);
    if (docs != null) {
      return docs.map((d) => VehicleModel.fromMap(d.data(), d.id)).toList();
    }
    final ids = await _candidateShopIds(shopId);
    return _inMemoryVehicles.where((v) => ids.contains(v.shopId)).toList();
  }

  /// Customer discovery (F-M2, admin audit 2026-11-14): the shop's
  /// fleet as a customer sees it. Cars the admin hid or rejected
  /// are excluded — the decision [AdminShopsDataSource.setCarReview]
  /// writes is mirrored onto the vehicle doc as `listing_status`,
  /// and that mirror is what discovery filters on.
  ///
  /// Why the mirror, not `car_reviews` (2026-12-03): customers
  /// cannot read `car_reviews` at all — the Firestore rules only
  /// allow admins (and the review docs carry no `shopId`, so even
  /// the shop-owner branch never matches). The old code read the
  /// whole `car_reviews` collection, the read was denied, and the
  /// filter failed OPEN, so pending cars stayed visible even with
  /// `displayUnverifiedCars` OFF. The mirror lives on the vehicle
  /// doc itself (publicly readable) and is written by setCarReview
  /// in the same batch as the review doc, so the two cannot
  /// disagree. A missing mirror means never reviewed, i.e. pending.
  /// The plain [getShopVehicles] is deliberately NOT filtered: the
  /// owner still needs to see their own hidden/rejected cars (and
  /// existing bookings behind them) in the owner app.
  ///
  /// Unverified cars (2026-12-03): a car is approved only when its
  /// mirror status is 'approved'. When `displayUnverifiedCars` is
  /// OFF, pending cars are excluded too; when ON (default) they
  /// show, exactly as before. Hidden / rejected cars stay excluded
  /// whatever the toggle says. When Firestore itself is unreachable
  /// the in-memory sample fleet has no review state, so the list is
  /// returned unfiltered (fail open, as before) rather than
  /// stranding every car on an outage.
  Future<List<VehicleEntity>> getCustomerShopVehicles(
      String shopId) async {
    final docs = await _shopVehicleDocs(shopId);
    if (docs == null) return getShopVehicles(shopId);
    final vehicles =
        docs.map((d) => VehicleModel.fromMap(d.data(), d.id)).toList();
    final statuses = <String, String>{
      for (final d in docs)
        d.id: (d.data()['listing_status'] as String?) ?? '',
    };
    var visible = vehicles
        .where((v) =>
            statuses[v.vehicleId] != 'hidden' &&
            statuses[v.vehicleId] != 'rejected')
        .toList();
    if (await _displayUnverifiedCars()) return visible;
    return visible
        .where((v) => statuses[v.vehicleId] == 'approved')
        .toList();
  }

  /// Customer discovery, single car (F-M2): null when the admin hid
  /// or rejected this car, so a deep link / saved car cannot be
  /// opened and booked after moderation. Owner callers keep using
  /// [getVehicleById], which never hides.
  ///
  /// Unverified cars (2026-12-03): null also when the car is not
  /// admin-approved and `displayUnverifiedCars` is OFF. The decision
  /// is read from the vehicle's own `listing_status` mirror (see
  /// [getCustomerShopVehicles] for why the `car_reviews` collection
  /// cannot be used here). A missing mirror is pending, so an
  /// unreviewed car is hidden too while the toggle is off. When
  /// Firestore itself cannot be read at all, the check fails open
  /// and [getVehicleById] falls back to the sample fleet, as before.
  Future<VehicleEntity?> getCustomerVehicleById(String vehicleId) async {
    try {
      final fs = _resolvedFirestore;
      if (fs != null) {
        final doc =
            await fs.collection('vehicles').doc(vehicleId).get();
        final data = doc.data();
        if (data != null) {
          final status = (data['listing_status'] as String?) ?? '';
          if (status == 'hidden' || status == 'rejected') return null;
          if (!await _displayUnverifiedCars() && status != 'approved') {
            return null;
          }
        }
      }
    } catch (_) {
      // Firestore unreachable: fail open, as before.
    }
    return getVehicleById(vehicleId);
  }

  /// The `displayUnverifiedCars` platform setting (default ON).
  /// A failed read fails OPEN (show) — discovery must not strand
  /// every car on an outage.
  Future<bool> _displayUnverifiedCars() async {
    try {
      return await (platformSettings ??
              const PlatformSettingsRepository())
          .displayUnverifiedCars();
    } catch (_) {
      return true;
    }
  }

  /// Phase A (A1): fetch one vehicle by id from the top-level `vehicles`
  /// collection. The customer vehicle route needs this — the customer does
  /// not know the shop up front, so the owner's per-shop list cannot be
  /// used. Falls back to the in-memory sample fleet when Firestore is
  /// unreachable (tests / offline).
  Future<VehicleEntity?> getVehicleById(String vehicleId) async {
    final fs = _resolvedFirestore;
    if (fs != null) {
      try {
        final doc = await fs.collection('vehicles').doc(vehicleId).get();
        if (doc.exists && doc.data() != null) {
          return VehicleModel.fromMap(doc.data()!, doc.id);
        }
      } catch (e) {
        // CU-M6: a failed read is not "not found" — the in-memory
        // copy still answers when offline, but when there is none
        // the error is rethrown so the caller can show an error
        // state with retry instead of a not-found screen. The two
        // owner callers already wrap this in try/catch, so their
        // behaviour is unchanged (a failure still reads as null).
        try {
          return _inMemoryVehicles.firstWhere((v) => v.vehicleId == vehicleId);
        } catch (_) {
          rethrow;
        }
      }
    }
    try {
      return _inMemoryVehicles.firstWhere((v) => v.vehicleId == vehicleId);
    } catch (_) {
      return null;
    }
  }

  Future<void> addVehicle({
    required String shopId,
    required VehicleEntity vehicle,
  }) async {
    // Shop-id mismatch (2026-11-11): the caller passes the owner's UID,
    // but the vehicle must be stored under the shop DOCUMENT id or the
    // customer shop page never finds it. The stored model — Firestore
    // write, in-memory add and queued offline write alike — carries the
    // canonical id; writing `vehicle.shopId` verbatim would silently
    // undo the fix (this method's `shopId` parameter used to be
    // ignored entirely: `toMap()` carries the entity's own id).
    final canonicalShopId = await _canonicalShopId(shopId);
    final model =
        VehicleModel.fromEntity(vehicle).copyWith(shopId: canonicalShopId);
    _inMemoryVehicles.add(model);

    final written = await _writeVehicleDoc(
      vehicle.vehicleId,
      {
        ...model.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      },
    );
    if (!written) {
      await _queueVehicleWrite(vehicle.vehicleId, model.toMap());
    }
  }

  Future<void> updateVehicleRates({
    required String vehicleId,
    required VehicleRatesEntity rates,
  }) async {
    final ratesModel = VehicleRatesModel.fromEntity(rates);
    final idx = _inMemoryVehicles.indexWhere((v) => v.vehicleId == vehicleId);
    if (idx != -1) {
      _inMemoryVehicles[idx] =
          _inMemoryVehicles[idx].copyWith(rates: ratesModel);
    }

    final fields = <String, dynamic>{'rates': ratesModel.toMap()};
    final written = await _writeVehicleDoc(vehicleId, fields);
    if (!written) await _queueVehicleWrite(vehicleId, fields);
  }

  Future<void> updateVehicleStatus({
    required String vehicleId,
    required String status,
  }) async {
    final idx = _inMemoryVehicles.indexWhere((v) => v.vehicleId == vehicleId);
    if (idx != -1) {
      _inMemoryVehicles[idx] =
          _inMemoryVehicles[idx].copyWith(status: status);
    }

    final fields = <String, dynamic>{'status': status};
    final written = await _writeVehicleDoc(vehicleId, fields);
    if (!written) await _queueVehicleWrite(vehicleId, fields);
  }

  /// Updates optional compliance document expiry dates on a vehicle.
  Future<void> updateVehicleComplianceExpiries({
    required String vehicleId,
    DateTime? insuranceExpiryDate,
    DateTime? tokenTaxExpiryDate,
    DateTime? fitnessCertExpiryDate,
  }) async {
    final idx = _inMemoryVehicles.indexWhere((v) => v.vehicleId == vehicleId);
    if (idx != -1) {
      _inMemoryVehicles[idx] = _inMemoryVehicles[idx].copyWith(
        insuranceExpiryDate: insuranceExpiryDate,
        tokenTaxExpiryDate: tokenTaxExpiryDate,
        fitnessCertExpiryDate: fitnessCertExpiryDate,
      );
    }
    final fields = <String, dynamic>{
      if (insuranceExpiryDate != null)
        'insuranceExpiryDate': insuranceExpiryDate.toIso8601String(),
      if (tokenTaxExpiryDate != null)
        'tokenTaxExpiryDate': tokenTaxExpiryDate.toIso8601String(),
      if (fitnessCertExpiryDate != null)
        'fitnessCertExpiryDate': fitnessCertExpiryDate.toIso8601String(),
    };
    if (fields.isEmpty) return;
    final written = await _writeVehicleDoc(vehicleId, fields);
    if (!written) await _queueVehicleWrite(vehicleId, fields);
  }

  /// Phase B (F1): the odometer advances by the trip at return, so
  /// the fleet's mileage stays true instead of freezing at the
  /// value recorded when the car was added.
  Future<void> updateVehicleMileage({
    required String vehicleId,
    required int mileageKm,
  }) async {
    final idx = _inMemoryVehicles.indexWhere((v) => v.vehicleId == vehicleId);
    if (idx != -1) {
      _inMemoryVehicles[idx] =
          _inMemoryVehicles[idx].copyWith(mileageKm: mileageKm);
    }

    final fields = <String, dynamic>{'mileageKm': mileageKm};
    final written = await _writeVehicleDoc(vehicleId, fields);
    if (!written) await _queueVehicleWrite(vehicleId, fields);
    // Oil-change intimation: notify owner when trip mileage approaches or passes nextOilDueKm.
    if (idx != -1) {
      final v = _inMemoryVehicles[idx];
      final due = v.nextOilDueKm;
      if (due != null && due > 0 && mileageKm >= due - 500) {
        final remaining = due - mileageKm;
        final msg = remaining <= 0
            ? '${v.displayName} (${v.plateNumber}) is overdue for oil change by ${remaining.abs()} km.'
            : '${v.displayName} (${v.plateNumber}) oil change due in $remaining km (at $due km).';
        try {
          if (sl.isRegistered<NotificationDataSource>()) {
            await sl<NotificationDataSource>().createNotification(
              shopId: v.shopId,
              title: remaining <= 0 ? 'Oil Change Overdue' : 'Oil Change Due Soon',
              body: msg,
              type: 'maintenance_due',
            );
          }
        } catch (_) {}
      }
    }
  }

  /// Phase B (B2): writes the whole pricing set. The in-memory list gets
  /// the full updated entity; Firestore gets the same fields (the
  /// pricing subset of `toMap`, so the document keeps its identity
  /// fields untouched).
  Future<void> updateVehiclePricing({
    required String vehicleId,
    required VehicleEntity vehicle,
  }) async {
    final model = VehicleModel.fromEntity(vehicle);
    final idx = _inMemoryVehicles.indexWhere((v) => v.vehicleId == vehicleId);
    if (idx != -1) {
      _inMemoryVehicles[idx] = model;
    }

    final map = model.toMap();
    // Firestore deletes a field on a null update value, so only
    // send the fields that are actually set.
    final update = <String, dynamic>{
      'rates': map['rates'],
      'packages': map['packages'] ?? [],
      'isSelfDriveAvailable': model.isSelfDriveAvailable,
      'isWithDriverAvailable': model.isWithDriverAvailable,
      if (map['weeklyRate'] != null) 'weeklyRate': map['weeklyRate'],
      if (map['monthlyRate'] != null) 'monthlyRate': map['monthlyRate'],
      if (map['customRates'] != null) 'customRates': map['customRates'],
      if (map['securityDepositPkr'] != null)
        'securityDepositPkr': map['securityDepositPkr'],
      if (map['advanceRequiredPkr'] != null)
        'advanceRequiredPkr': map['advanceRequiredPkr'],
      // 2026-12-03: the per-vehicle advance percentage — without
      // this line a percent saved from the editors never reached
      // Firestore (the in-memory list has the full model, so only
      // the persisted write dropped it).
      if (map['advance_percent'] != null)
        'advance_percent': map['advance_percent'],
      if (map['extraHourPkr'] != null)
        'extraHourPkr': map['extraHourPkr'],
      if (map['extraDayPkr'] != null)
        'extraDayPkr': map['extraDayPkr'],
      if (map['outCityExtraHourPkr'] != null)
        'outCityExtraHourPkr': map['outCityExtraHourPkr'],
      if (map['outCityExtraDayPkr'] != null)
        'outCityExtraDayPkr': map['outCityExtraDayPkr'],
      if (map['withDriverSurchargePkr'] != null)
        'withDriverSurchargePkr': map['withDriverSurchargePkr'],
      if (map['fuelPolicy'] != null) 'fuelPolicy': map['fuelPolicy'],
      if (map['homeCity'] != null) 'homeCity': map['homeCity'],
      if (map['homeCityRadiusKm'] != null)
        'homeCityRadiusKm': map['homeCityRadiusKm'],
      // 2026-12-03: per-city out-of-city rates — without this line,
      // edits from the out-of-city rules screen and the rate matrix
      // never reached Firestore (the in-memory list has the full
      // model, so only the persisted write dropped them). Always
      // written, even when empty, so removing all rows clears the
      // field instead of leaving stale rates behind.
      'city_rates': map['city_rates'] ?? [],
      // 2026-12-04: which shop defaults this car offers — same
      // lesson: always written, even when empty, so un-linking
      // every default clears the field.
      'selected_shop_default_ids': map['selected_shop_default_ids'] ?? [],
      if (map['driverNightStayPkr'] != null)
        'driverNightStayPkr': map['driverNightStayPkr'],
      if (map['tollsPaidBy'] != null) 'tollsPaidBy': map['tollsPaidBy'],
    };
    final written = await _writeVehicleDoc(vehicleId, update);
    if (!written) await _queueVehicleWrite(vehicleId, update);
  }

  /// Car-details edit: writes the identity subset only, plus the
  /// deposit/advance policy fields edited on that screen. The
  /// in-memory list gets the full updated entity; Firestore gets the
  /// same fields (the identity subset of `toMap`, so the document
  /// keeps its rates, packages and other pricing policy untouched).
  Future<void> updateVehicleDetails({
    required String vehicleId,
    required VehicleEntity vehicle,
  }) async {
    final model = VehicleModel.fromEntity(vehicle);
    final idx = _inMemoryVehicles.indexWhere((v) => v.vehicleId == vehicleId);
    if (idx != -1) {
      _inMemoryVehicles[idx] = model;
    }

    final map = model.toMap();
    // Firestore deletes a field on a null update value, so only
    // send the fields that are actually set.
    final update = <String, dynamic>{
      'make': model.make,
      'model': model.model,
      'year': model.year,
      'plateNumber': model.plateNumber,
      'category': model.category,
      'transmission': model.transmission,
      'fuelType': model.fuelType,
      'seats': model.seats,
      'features': model.features,
      'status': model.status,
      if (map['color'] != null) 'color': map['color'],
      if (map['imageUrl'] != null) 'imageUrl': map['imageUrl'],
      // 2026-12-03: the deposit/advance policy edited in the car
      // editor. A deposit of 0 means "off" (readers treat null or
      // 0 as no deposit), so it is written, not omitted.
      'securityDepositPkr': map['securityDepositPkr'] ?? 0,
      if (map['advance_percent'] != null)
        'advance_percent': map['advance_percent'],
    };
    final written = await _writeVehicleDoc(vehicleId, update);
    if (!written) await _queueVehicleWrite(vehicleId, update);
  }
}
