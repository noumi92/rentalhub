import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../../../core/data/offline_sync_queue.dart';
import '../../../../core/data/sync_engine.dart';
import '../../../../core/data/sync_queue_entry.dart';
import '../../../../core/error/exceptions.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../core/utils/shop_id_resolution.dart';
import '../../../blacklist/data/datasources/blacklist_remote_data_source.dart';
import '../../../finance/data/services/booking_ledger_service.dart';
import '../../../notifications/data/datasources/notification_data_source.dart';
import '../../domain/entities/booking_entity.dart';
import '../../domain/entities/booking_extension_entity.dart';
import '../../utils/booking_extension_calculator.dart';
import '../../utils/unverified_shop_gate.dart';
import '../models/booking_model.dart';

class BookingRemoteDataSource {
  final FirebaseFirestore? _firestore;
  final NotificationDataSource? _notifications;
  final BlacklistRemoteDataSource? _blacklist;

  /// Customer rework (Worker E): the unverified-shop gate. Null in
  /// tests and legacy callers — the review screen is the primary
  /// gate and this is the backstop for callers that bypass it.
  final UnverifiedShopBookingGate? unverifiedShopGate;

  /// Phase B (B1/B3): the persisted pending-write store. When set,
  /// a Firestore write that fails (offline) is queued here instead
  /// of living only in memory — the booking survives a restart and
  /// syncs on reconnect. Null in tests, where the in-memory
  /// fallback keeps the old behaviour.
  final OfflineSyncQueue? syncQueue;

  /// Financial audit (2026-11-20): posts booking cash to the
  /// ledger (see [BookingLedgerService]). Null in tests and legacy
  /// callers — the booking write still lands, just unledgered.
  /// Best-effort by design: a ledger failure must never fail the
  /// booking it describes.
  final BookingLedgerService? ledgerService;

  final Map<String, BookingModel> _inMemoryFallback = {};
  static int _idSeq = 0;

  /// Live booking updates (Item 2): every create / status / payment
  /// change notifies this broadcast feed, so the in-memory fallback
  /// branches of the streams below re-emit instead of freezing at
  /// their first value. The Firestore branches are already live via
  /// snapshots; this feed is what makes submit-then-see-it work
  /// offline and in tests, where there is no Firestore app. Writes
  /// still go through the sync queue exactly as before — this only
  /// announces that the local state changed.
  final StreamController<void> _bookingChanges =
      StreamController<void>.broadcast();

  /// The change feed itself, for callers that want a refresh
  /// trigger without a bookings payload.
  Stream<void> get bookingChanges => _bookingChanges.stream;

  void _notifyBookingChanged() {
    if (!_bookingChanges.isClosed) _bookingChanges.add(null);
  }

  /// A fallback stream that yields the current local read now and
  /// re-yields it on every [_notifyBookingChanged]. Built with
  /// `yield*` (not `await for`): cancelling the subscription must
  /// unwind the generator, and an `await for` over the broadcast
  /// change feed never completes its cancel — a widget test that
  /// cancels on dispose hangs on it.
  Stream<T> _liveFallback<T>(T Function() read) async* {
    yield read();
    yield* _bookingChanges.stream.map((_) => read());
  }

  BookingRemoteDataSource(
      {FirebaseFirestore? firestore,
      NotificationDataSource? notifications,
      BlacklistRemoteDataSource? blacklist,
      this.unverifiedShopGate,
      this.syncQueue,
      this.ledgerService})
      : _firestore = firestore,
        _notifications = notifications,
        _blacklist = blacklist;

  FirebaseFirestore? get _resolvedFirestore {
    if (_firestore != null) return _firestore;
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  /// Shop-id mismatch (2026-11-15, rulebook D12): the shop DOCUMENT
  /// id a new booking for this shop must carry. The walk-in flow
  /// resolves the signed-in owner's bare UID through this before
  /// writing; the customer flow already writes the document id.
  Future<String> canonicalShopIdFor(String shopId) =>
      canonicalShopId(_resolvedFirestore, shopId);

  /// Phase B (G2): owner notifications are best-effort — a failed
  /// write must never fail the booking it describes.
  Future<void> _notify({
    required String shopId,
    required String title,
    required String body,
    required String type,
    String? bookingId,
  }) async {
    final ds = _notifications;
    if (ds == null) return;
    try {
      await ds.createNotification(
        shopId: shopId,
        title: title,
        body: body,
        type: type,
        bookingId: bookingId,
      );
    } catch (_) {}
  }

  /// Customer in-app notifications (best-effort; skipped for walk-ins).
  Future<void> _notifyCustomer({
    required BookingEntity booking,
    required String title,
    required String body,
    required String type,
  }) async {
    final ds = _notifications;
    if (ds == null) return;
    if (booking.origin == 'walk_in' ||
        booking.customerId.isEmpty ||
        booking.customerId.startsWith('walkin-')) {
      return;
    }
    try {
      await ds.createCustomerNotification(
        customerId: booking.customerId,
        shopId: booking.shopId,
        title: title,
        body: body,
        type: type,
        bookingId: booking.bookingId,
      );
    } catch (_) {}
  }

  /// Phase B (B4): validate-before-queue. A booking payload with
  /// no id or no parties is rejected loudly, never queued.
  void _validateBookingMap(Map<String, dynamic> map) {
    final id = map['bookingId'] as String?;
    if (id == null || id.isEmpty) {
      throw ArgumentError('Cannot queue a booking with no bookingId.');
    }
    for (final field in ['customerId', 'shopId', 'vehicleId']) {
      final value = map[field] as String?;
      if (value == null || value.isEmpty) {
        throw ArgumentError('Cannot queue a booking with no $field.');
      }
    }
  }

  /// Phase B (B1): a failed Firestore write goes to the persisted
  /// queue instead of dying in memory. No queue wired (tests) → the
  /// old in-memory fallback is all there is. Only the booking id is
  /// validated here: update payloads are partial (`{'fields': …}`),
  /// so the full-map check lives in `createBookingRequest` only.
  Future<void> _queueWrite(
    String kind,
    String bookingId,
    Map<String, dynamic> payload,
  ) async {
    final queue = syncQueue;
    if (queue == null) return;
    if (bookingId.isEmpty) {
      throw ArgumentError('Cannot queue a booking with no bookingId.');
    }
    await queue.enqueue(
      kind: kind,
      entityId: bookingId,
      payload: payload,
    );
  }

  /// Phase B (B3): the engine's handler for a queued booking
  /// create. Merge-set by doc id makes the retry idempotent.
  Future<bool> syncQueuedCreate(
      SyncQueueEntry entry, SyncEngine engine) async {
    final fs = _resolvedFirestore;
    if (fs == null) return false;
    try {
      final map = Map<String, dynamic>.from(entry.payload);
      await fs.collection('bookings').doc(entry.entityId).set(
        {
          ...map,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      // The queued create just landed: live listeners re-read.
      _notifyBookingChanged();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Phase B (B3): the engine's handler for a queued booking
  /// update (status / proof / verification fields).
  Future<bool> syncQueuedUpdate(
      SyncQueueEntry entry, SyncEngine engine) async {
    final fs = _resolvedFirestore;
    if (fs == null) return false;
    try {
      final fields =
          Map<String, dynamic>.from(entry.payload['fields'] as Map? ?? {});
      // Fix 2 (2026-11-21, queued-proof drain race): the second
      // drain path for a proof. `updatePaymentProof` queues a
      // `booking_update` with `status: payment_submitted` when its
      // own Firestore write fails (offline) — alongside the
      // `upload` entry the proof service queues — and this handler
      // used to merge-set those fields blindly, bypassing the
      // `updatePaymentProof` hard reject the same way the upload
      // handler did. Re-check the LIVE status first: if the
      // booking is no longer awaiting verification (`approved` /
      // `payment_submitted` — the re-file case), drop the whole
      // stale entry (return true: intentional, not a failure) so
      // the proof URL/TID cannot overwrite the verified proof
      // either. A missing/unreadable doc returns false so the
      // entry stays queued and retries once the booking exists.
      if (fields['status'] == 'payment_submitted') {
        final live = await fs
            .collection('bookings')
            .doc(entry.entityId)
            .get();
        final liveStatus = live.data()?['status'] as String?;
        if (liveStatus == null) return false;
        if (!const {'approved', 'payment_submitted'}
            .contains(liveStatus)) {
          return true;
        }
      }
      await fs.collection('bookings').doc(entry.entityId).set(
        {
          ...fields,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      // The queued update just landed: live listeners re-read.
      _notifyBookingChanged();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Phase B (B1): bookings that exist only in the queue (created
  /// offline, not yet synced) so reads see them.
  Future<List<BookingModel>> _pendingQueueBookings() async {
    final queue = syncQueue;
    if (queue == null) return [];
    final entries = await queue.pendingEntries();
    final out = <BookingModel>[];
    for (final entry in entries) {
      if (entry.kind == 'booking_create') {
        try {
          out.add(BookingModel.fromMap(
              Map<String, dynamic>.from(entry.payload), entry.entityId));
        } catch (_) {}
      }
    }
    return out;
  }

  /// Phase B (B1): pending status/proof updates for one booking,
  /// applied on top of the stored model so reads show the latest
  /// local state while the server write is still queued.
  Future<BookingModel> _applyPendingUpdates(BookingModel model) async {
    final queue = syncQueue;
    if (queue == null) return model;
    final entries = await queue.entriesForEntity(model.bookingId);
    var map = model.toMap();
    var changed = false;
    for (final entry in entries) {
      if (entry.kind != 'booking_update') continue;
      final fields =
          Map<String, dynamic>.from(entry.payload['fields'] as Map? ?? {});
      map = {...map, ...fields};
      changed = true;
    }
    if (!changed) return model;
    try {
      return BookingModel.fromMap(map, model.bookingId);
    } catch (_) {
      return model;
    }
  }

  /// Phase B (B4): every write carries a server timestamp for
  /// ordering (D7: server timestamp wins for status fields) and
  /// uses merge semantics so a concurrent change to another field
  /// is never clobbered.
  Future<bool> _writeBookingDoc(
    String bookingId,
    Map<String, dynamic> data, {
    bool rethrowPermissionError = false,
  }) async {
    final fs = _resolvedFirestore;
    if (fs == null) return false;
    try {
      await fs.collection('bookings').doc(bookingId).set(
        {...data, 'updatedAt': FieldValue.serverTimestamp()},
        SetOptions(merge: true),
      );
      return true;
    } on FirebaseException catch (e) {
      debugPrint('Booking write failed for $bookingId (${e.code}): ${e.message}');
      if (rethrowPermissionError &&
          (e.code == 'permission-denied' || e.code == 'not-found')) {
        rethrow;
      }
      return false;
    } catch (e) {
      debugPrint('Booking write failed for $bookingId: $e');
      return false;
    }
  }

  /// Phase B (B1): merges queued offline creates into a list
  /// result (deduped by id) and applies queued updates, so lists
  /// show the latest local state while server writes are pending.
  /// Pending offline creates are merged into reads so an
  /// offline-filed booking shows up immediately. They must be
  /// filtered to the query's scope: an unfiltered merge let a
  /// pending booking for one vehicle block a different vehicle's
  /// picker (the out-of-city picker tests failed after 22:00, when
  /// the picker's now+2h default crossed into a queued booking's
  /// first day for another car), and the same leak applied to
  /// customer and shop lists — a pending booking for customer A
  /// showed in customer B's "My Bookings". Pass the scope the
  /// caller queried by, and only that scope's pending creates
  /// are merged.
  Future<List<BookingModel>> _mergePendingInto(
    List<BookingModel> list, {
    String? vehicleId,
    String? customerId,
    Set<String>? shopIds,
  }) async {
    final pending = await _pendingQueueBookings();
    final byId = {for (final b in list) b.bookingId: b};
    for (final p in pending) {
      if (vehicleId != null && p.vehicleId != vehicleId) continue;
      if (customerId != null && p.customerId != customerId) continue;
      if (shopIds != null && !shopIds.contains(p.shopId)) continue;
      byId.putIfAbsent(p.bookingId, () => p);
    }
    final out = <BookingModel>[];
    for (final b in byId.values) {
      out.add(await _applyPendingUpdates(b));
    }
    return out;
  }

  Future<BookingModel> createBookingRequest({
    required String customerId,
    required String shopId,
    required String vehicleId,
    required String packageType,
    required bool isWithDriver,
    required DateTime pickupTime,
    required DateTime returnTime,
    required int totalAmount,
    required int advanceRequired,
    String? vehicleName,
    String? vehiclePlate,
    String? shopName,
    String? shopPhone,
    String? customerName,
    String? customerPhone,
    String? notes,
    String? customerCnic,
    String? guarantorName,
    String? guarantorCnic,
    String? guarantorPhone,
    String? guarantorRelation,
    String? origin,
    String tripType = 'in_city',
    int? kmLimit,
    String? destinationSummary,
    double? depositAmountPkr,
    double? discountAmountPkr,
    String? advancePaymentMethod,
    String? depositPaymentMethod,
    // Customer rate offer (2026-12-03): a positive offered total,
    // or null for a normal fixed-price booking. Walk-in callers
    // never pass one.
    int? offeredPricePkr,
    String? offerStatus,
    int? odometerStart,
  }) async {
    if (offeredPricePkr != null && offeredPricePkr <= 0) {
      throw ArgumentError('An offered price must be more than Rs. 0.');
    }
    // Phase C (C2): the booking-time blacklist check. The owner
    // walk-in flow already refuses blacklisted CNICs; the customer
    // online flow did not — a blacklisted customer could book online
    // unchecked. The check runs here so every caller is covered, and
    // a missing Firestore connection fails open (the walk-in path
    // behaves the same way when offline).
    final blacklist = _blacklist;
    if (blacklist != null) {
      for (final cnic in [customerCnic, guarantorCnic]) {
        if (cnic != null && cnic.trim().isNotEmpty) {
          if (await blacklist.isCnicBlacklisted(cnic)) {
            throw const ServerException(
              message:
                  'This CNIC is on the shared RentalHub blacklist. Please contact the showroom.',
            );
          }
        }
      }
    }
    // Customer rework (Worker E): backstop for callers that bypass
    // the review screen's gate. Walk-in bookings (the owner at the
    // counter) are exempt — the setting governs customer bookings.
    // A missing gate or a failed lookup fails open, like the
    // blacklist check above.
    // Booking source: explicit when the caller knows it (walk-in
    // passes 'walk_in', the online review flow 'online'); otherwise
    // derived from the customerId the same way fromMap backfills
    // older docs, so a direct caller can never file a booking with
    // no origin. Resolved FIRST: the walk-in exemption below and the
    // notification rule both key off it, not off the customerId
    // prefix — a walk-in for a REGISTERED customer carries a real
    // customerId, not a 'walkin-…' one.
    final resolvedOrigin = origin ??
        (customerId.startsWith('walkin-') ? 'walk_in' : 'online');
    final gate = unverifiedShopGate;
    // Admin-integration audit (2026-11-10): a suspended shop takes
    // no bookings at all — online or walk-in. Suspension is a
    // platform sanction, not the unverified-booking setting, so the
    // walk-in exemption does not apply here.
    if (gate != null && await gate.isShopSuspended(shopId: shopId)) {
      throw const ServerException(
        message:
            'This shop is currently suspended by the platform. Bookings are disabled.',
      );
    }
    if (gate != null && resolvedOrigin != 'walk_in') {
      if (!await gate.isBookingAllowed(shopId: shopId)) {
        throw const ServerException(
          message:
              'Bookings from unverified shops are currently disabled by the platform.',
        );
      }
      if (!await gate.isCustomerBookingAllowed(customerId: customerId)) {
        throw const ServerException(
          message:
              'Your KYC verification is pending. Only KYC-verified customers can place online bookings right now.',
        );
      }
      // Unverified cars (2026-12-03): even a verified shop's car
      // needs admin approval — a pending car books only while the
      // platform allows it. Walk-in stays exempt, like the shop gate.
      if (!await gate.isCarBookingAllowed(vehicleId: vehicleId)) {
        throw const ServerException(
          message:
              'This car is waiting for admin approval. Bookings are disabled until it is approved.',
        );
      }
    }
    // Booking source: explicit when the caller knows it (walk-in
    // passes 'walk_in', the online review flow 'online'); otherwise
    // derived from the customerId the same way fromMap backfills
    // older docs, so a direct caller can never file a booking with
    // no origin.
    // Millisecond ids can collide when two bookings are created back
    // to back, so a per-process counter keeps each id unique.
    final id =
        'RH-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}-${_idSeq++}';
    final model = BookingModel(
      bookingId: id,
      customerId: customerId,
      shopId: shopId,
      vehicleId: vehicleId,
      packageType: packageType,
      isWithDriver: isWithDriver,
      pickupTime: pickupTime,
      returnTime: returnTime,
      totalAmount: totalAmount,
      advanceRequired: advanceRequired,
      advancePaid: 0,
      remainingBalance: totalAmount,
      status: 'requested',
      vehicleName: vehicleName,
      vehiclePlate: vehiclePlate,
      shopName: shopName,
      shopPhone: shopPhone,
      customerName: customerName,
      customerPhone: customerPhone,
      notes: notes,
      customerCnic: customerCnic,
      guarantorName: guarantorName,
      guarantorCnic: guarantorCnic,
      guarantorPhone: guarantorPhone,
      guarantorRelation: guarantorRelation,
      origin: resolvedOrigin,
      tripType: tripType,
      kmLimit: kmLimit,
      destinationSummary: destinationSummary,
      depositAmountPkr: depositAmountPkr,
      discountAmountPkr: discountAmountPkr,
      advancePaymentMethod: advancePaymentMethod,
      depositPaymentMethod: depositPaymentMethod,
      offeredPricePkr: offeredPricePkr,
      offerStatus:
          offeredPricePkr != null ? (offerStatus ?? 'pending') : null,
      odometerStart: odometerStart,
    );

    _inMemoryFallback[id] = model;

    // Phase B (B1/B4): merge-set + server timestamps; on failure
    // the booking is queued (persisted) instead of living only in
    // memory — an offline request is never silently lost.
    final written = await _writeBookingDoc(id, {
      ...model.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (!written) {
      // Phase B (B4): validate the full map before queueing — a
      // booking with no id or no parties is rejected loudly, never
      // queued.
      _validateBookingMap(model.toMap());
      await _queueWrite('booking_create', id, model.toMap());
    } else {
      await _syncBookedSlot(model);
    }

    // Phase B (G2): an online request alerts the shop. Walk-in
    // bookings do not — the owner is standing at the counter when
    // those are made (keyed off origin, not the customerId prefix,
    // so a walk-in for a registered customer stays silent too).
    if (resolvedOrigin != 'walk_in') {
      await _notify(
        shopId: shopId,
        title: 'New booking request',
        body:
            '${customerName ?? 'A customer'} requested ${vehicleName ?? 'a car'} • $packageType • Rs. ${formatRs(totalAmount)}${offeredPricePkr != null ? ' • offered Rs. ${formatRs(offeredPricePkr)}' : ''}',
        type: 'booking_request',
        bookingId: id,
      );
    }

    // Live updates (Item 2): the booking is in the local store
    // now, so every subscribed list re-reads — the customer sees
    // it in Bookings / Home / Wallet and the owner in triage and
    // on the dashboard without navigating away and back.
    _notifyBookingChanged();
    return model;
  }

  /// Updates the starting and/or return odometer reading on a booking so
  /// booking history can display start/end odometer and total mileage driven.
  Future<BookingEntity?> updateBookingOdometer({
    required String bookingId,
    int? odometerStart,
    int? odometerEnd,
  }) async {
    final fields = <String, dynamic>{
      if (odometerStart != null && odometerStart >= 0)
        'odometerStart': odometerStart,
      if (odometerEnd != null && odometerEnd >= 0) 'odometerEnd': odometerEnd,
    };
    if (fields.isEmpty) return _inMemoryFallback[bookingId];
    final current = _inMemoryFallback[bookingId];
    BookingModel? updated;
    if (current != null) {
      updated = BookingModel.fromEntity(current.copyWith(
        odometerStart: odometerStart ?? current.odometerStart,
        odometerEnd: odometerEnd ?? current.odometerEnd,
      ));
      _inMemoryFallback[bookingId] = updated;
    }
    final written = await _writeBookingDoc(bookingId, fields);
    if (!written) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    }
    _notifyBookingChanged();
    return updated;
  }

  /// O18: approving with an assigned account also carries
  /// [selectedPaymentAccount] (the account number the customer pays
  /// into) and [paymentDeadline] (now + 30 minutes, display-only —
  /// nothing auto-cancels on it). Both ride the same `fields` map
  /// as the status, so the offline queue replays them together
  /// (syncQueuedUpdate merge-sets `fields`) and reads see them via
  /// _applyPendingUpdates.
  Future<BookingEntity> updateBookingStatus({
    required String bookingId,
    required String status,
    String? rejectionReason,
    String? selectedPaymentAccount,
    DateTime? paymentDeadline,
    int? kmLimit,
    // 2026-12-03: the owner-adjusted advance and deposit at
    // approval — the computed advance amount and the deposit
    // amount (0 when the deposit is turned off for this booking).
    int? advanceRequired,
    double? depositAmountPkr,
    // 2026-12-03: accepting a customer offer writes the offered
    // total into the booking and marks the offer 'accepted';
    // rejecting marks it 'rejected'. Null leaves both untouched,
    // so non-offer bookings behave exactly as before.
    int? totalAmount,
    String? offerStatus,
    String? advancePaymentMethod,
    DateTime? pickupTime,
    DateTime? returnTime,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    if (const {'completed', 'cancelled', 'rejected'}.contains(existing.status) &&
        status != existing.status &&
        status != 'disputed') {
      throw StateError(
        'Cannot transition booking $bookingId from terminal status '
        '${existing.status} to $status.',
      );
    }
    final updated = existing.copyWith(
      status: status,
      pickupTime: pickupTime,
      returnTime: returnTime,
      rejectionReason: rejectionReason,
      selectedPaymentAccount: selectedPaymentAccount,
      paymentDeadline: paymentDeadline,
      kmLimit: kmLimit,
      advanceRequired: advanceRequired,
      depositAmountPkr: depositAmountPkr,
      totalAmount: totalAmount,
      offerStatus: offerStatus,
      advancePaymentMethod: advancePaymentMethod,
    );
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[bookingId] = model;

    final fields = <String, dynamic>{'status': status};
    if (pickupTime != null) {
      fields['pickupTime'] = pickupTime.toIso8601String();
    }
    if (returnTime != null) {
      fields['returnTime'] = returnTime.toIso8601String();
    }
    if (rejectionReason != null) {
      fields['rejectionReason'] = rejectionReason;
    }
    if (selectedPaymentAccount != null) {
      fields['selectedPaymentAccount'] = selectedPaymentAccount;
    }
    if (paymentDeadline != null) {
      fields['paymentDeadline'] = paymentDeadline.toIso8601String();
    }
    if (kmLimit != null) {
      fields['kmLimit'] = kmLimit;
    }
    if (advanceRequired != null) {
      fields['advanceRequired'] = advanceRequired;
    }
    if (depositAmountPkr != null) {
      fields['depositAmountPkr'] = depositAmountPkr;
    }
    if (totalAmount != null) {
      fields['totalAmount'] = totalAmount;
      fields['remainingBalance'] = updated.remainingBalance;
    }
    if (offerStatus != null) {
      fields['offerStatus'] = offerStatus;
    }
    if (advancePaymentMethod != null) {
      fields['advancePaymentMethod'] = advancePaymentMethod;
    }
    final written = await _writeBookingDoc(bookingId, fields);
    if (!written) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    } else {
      await _syncBookedSlot(model);
    }
    if (status == 'approved' && existing.status == 'requested') {
      await _notifyCustomer(
        booking: updated,
        title: 'Booking request approved',
        body:
            '${updated.shopName ?? 'Showroom'} approved ${updated.vehicleName ?? 'your booking'} • Pay advance Rs. ${formatRs(updated.advanceRequired)} to confirm.',
        type: 'booking_approved',
      );
    } else if (status == 'rejected') {
      await _notifyCustomer(
        booking: updated,
        title: 'Booking request declined',
        body:
            '${updated.shopName ?? 'Showroom'} declined ${updated.vehicleName ?? 'your booking'}${rejectionReason != null && rejectionReason.isNotEmpty ? ': $rejectionReason' : '.'}',
        type: 'booking_rejected',
      );
    } else if (status == 'cancelled' && updated.origin != 'walk_in') {
      await _notify(
        shopId: updated.shopId,
        title: 'Booking cancelled',
        body:
            '${updated.customerName ?? 'A customer'} cancelled #$bookingId${rejectionReason != null && rejectionReason.isNotEmpty ? ' • $rejectionReason' : ''}',
        type: 'booking_cancelled',
        bookingId: bookingId,
      );
    }
    // Live updates (Item 2): an owner approve / reject (or any
    // status change) reaches the customer's lists immediately.
    _notifyBookingChanged();
    return model;
  }

  /// Phase B (D3): the owner rejects a payment proof. The booking
  /// goes back to 'approved' with the reason, so the customer can
  /// fix it and upload a new proof.
  Future<BookingEntity> rejectPaymentProof({
    required String bookingId,
    required String reason,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError('A reason is required to reject a proof.');
    }
    final existing = await getBookingById(bookingId);
    final updated = await updateBookingStatus(
      bookingId: bookingId,
      status: 'approved',
      rejectionReason: reason.trim(),
    );
    // Revert any unverified customer-submitted advancePaid so a rejected
    // proof never leaves phantom credit on the booking.
    BookingEntity result = updated;
    if (existing != null &&
        existing.status == 'payment_submitted' &&
        updated.advancePaid > 0) {
      result = updated.copyWith(advancePaid: 0);
      final revertedModel = BookingModel.fromEntity(result);
      _inMemoryFallback[bookingId] = revertedModel;
      final revertFields = <String, dynamic>{
        'advancePaid': 0,
        'remainingBalance': revertedModel.remainingBalance,
      };
      final written = await _writeBookingDoc(bookingId, revertFields);
      if (!written) {
        await _queueWrite('booking_update', bookingId, {'fields': revertFields});
      }
      _notifyBookingChanged();
    }
    await _notifyCustomer(
      booking: result,
      title: 'Payment proof rejected',
      body:
          '${result.shopName ?? 'Showroom'} requested a new payment proof for #$bookingId: ${reason.trim()}',
      type: 'payment_rejected',
    );
    return result;
  }

  Future<BookingEntity> updatePaymentProof({
    required String bookingId,
    required String paymentProofUrl,
    required String transactionId,
    int? advancePaid,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    // Next-step batch (2026-11-21): a proof (re-)submitted for a
    // booking already past payment must NEVER flip it back to
    // `payment_submitted` — verification is implicit in status ==
    // 'paid' and there is no proofVerified flag to re-check. Hard
    // reject here; the upload service, the cubit and the upload
    // view guard the same four statuses earlier so no receipt is
    // uploaded or queued for them either. Deliberately NOT
    // `rejected` / `disputed` / `requested`: a rejected proof goes
    // back to `approved` before a re-submit, and the other two are
    // an open question for the user (see batch report).
    if (const {'paid', 'active', 'completed', 'cancelled'}
        .contains(existing.status)) {
      throw StateError(
        'Cannot submit payment proof for a ${existing.status} booking '
        '($bookingId): the payment is already past verification.',
      );
    }
    final proofSubmittedAt = DateTime.now();
    final clampedAdvance = advancePaid?.clamp(0, existing.totalAmount);
    final resolvedAdvance = clampedAdvance ?? existing.advancePaid;
    final updated = existing.copyWith(
      status: 'payment_submitted',
      paymentProofUrl: paymentProofUrl.isEmpty ? null : paymentProofUrl,
      transactionId: transactionId,
      advancePaid: resolvedAdvance,
      proofSubmittedAt: proofSubmittedAt,
      clearRejectionReason: true,
    );
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[bookingId] = model;

    // Phase B (B3): when the proof image is still queued (empty
    // URL), the field is omitted entirely — a queued upload entry
    // writes the real URL when it lands, and a queued update here
    // must never clobber it back to empty.
    // Note: Do NOT mutate `advancePaid` or `remainingBalance` on Firestore
    // during customer proof submission — Firestore security rules enforce
    // `customerCoreFieldsUnchanged()` until the shop owner verifies payment
    // in [verifyPayment]. Record the customer's claimed amount separately.
    final fields = <String, dynamic>{
      'status': 'payment_submitted',
      'transactionId': transactionId,
      'rejectionReason': null,
      'proofSubmittedAt': proofSubmittedAt.toIso8601String(),
    };
    if (clampedAdvance != null && clampedAdvance > 0) {
      fields['claimedAdvancePaid'] = clampedAdvance;
    }
    if (paymentProofUrl.isNotEmpty) {
      fields['paymentProofUrl'] = paymentProofUrl;
    }
    final written = await _writeBookingDoc(
      bookingId,
      fields,
      rethrowPermissionError: true,
    );
    if (!written) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    } else {
      await _syncBookedSlot(model);
    }
    // Phase B (G2): the owner needs to know a proof is waiting.
    await _notify(
      shopId: existing.shopId,
      title: 'Payment proof submitted',
      body:
          '${existing.customerName ?? 'A customer'} uploaded payment proof for #$bookingId • TID $transactionId',
      type: 'payment_proof',
      bookingId: bookingId,
    );
    _notifyBookingChanged();
    return model;
  }

  /// Financial audit (2026-11-20): posts the verified advance to
  /// the ledger (best-effort — a ledger failure never fails the
  /// verification). The posting is idempotent
  /// (`LEDGER-<bookingId>-advance`), so re-verifying the same
  /// booking updates the one entry instead of doubling it.
  Future<void> _postAdvance(BookingEntity booking) async {
    final ledger = ledgerService;
    if (ledger == null) return;
    try {
      await ledger.postAdvance(
        booking: booking,
        amount: booking.advancePaid,
        selectedPaymentAccount: booking.selectedPaymentAccount,
      );
    } catch (_) {}
  }

  Future<BookingEntity> verifyPayment({
    required String bookingId,
    required int advanceAmount,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    if (const {'active', 'completed', 'cancelled', 'rejected'}
        .contains(existing.status)) {
      throw StateError(
        'Cannot verify payment for booking $bookingId in status '
        '${existing.status}.',
      );
    }
    // The verified amount is an absolute, like
    // [recordAdvancePayment] — never more than the booked total.
    final verified = advanceAmount.clamp(0, existing.totalAmount);
    final updated = existing.copyWith(
      status: 'paid',
      advancePaid: verified,
    );
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[bookingId] = model;

    final fields = <String, dynamic>{
      'status': 'paid',
      'advancePaid': verified,
      'remainingBalance': updated.remainingBalance,
      'rejectionReason': null,
    };
    final written = await _writeBookingDoc(
      bookingId,
      fields,
      rethrowPermissionError: true,
    );
    if (!written) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    } else {
      await _syncBookedSlot(model);
    }
    await _postAdvance(updated);
    await _notifyCustomer(
      booking: updated,
      title: 'Payment verified — Pickup Pass ready',
      body:
          'Rs. ${formatRs(verified)} advance verified for ${updated.vehicleName ?? '#$bookingId'}. Your digital QR pickup pass is ready.',
      type: 'payment_verified',
    );
    _notifyBookingChanged();
    return model;
  }

  /// Audit §5 item 1 (O16/O17): a walk-in advance that does not cover
  /// the required advance yet. The booking is `approved` — not `paid`
  /// — with the received amount recorded, so the remaining balance
  /// stays collectable. A full advance goes through [verifyPayment]
  /// instead; this method never marks a booking paid on its own
  /// unless the received amount covers the required advance.
  Future<BookingEntity> recordAdvancePayment({
    required String bookingId,
    required int advanceAmount,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    if (const {'completed', 'cancelled', 'rejected'}
        .contains(existing.status)) {
      throw StateError(
        'Cannot record advance for booking $bookingId in terminal status '
        '${existing.status}.',
      );
    }
    final received = advanceAmount.clamp(0, existing.totalAmount);
    final updated = existing.copyWith(
      status: (received > 0 && received >= existing.advanceRequired)
          ? 'paid'
          : 'approved',
      advancePaid: received,
    );
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[bookingId] = model;

    final fields = <String, dynamic>{
      'status': updated.status,
      'advancePaid': received,
      'remainingBalance': updated.remainingBalance,
    };
    final written = await _writeBookingDoc(bookingId, fields);
    if (!written) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    } else {
      await _syncBookedSlot(model);
    }
    await _postAdvance(updated);
    if (updated.status == 'paid') {
      await _notifyCustomer(
        booking: updated,
        title: 'Payment verified — Pickup Pass ready',
        body:
            'Rs. ${formatRs(received)} advance verified for ${updated.vehicleName ?? '#$bookingId'}. Your digital QR pickup pass is ready.',
        type: 'payment_verified',
      );
    }
    _notifyBookingChanged();
    return model;
  }
  /// remaining balance AFTER the advance — the handover balance and
  /// the remaining rent at return. Additive (unlike
  /// [verifyPayment], which sets the absolute advance): the
  /// collected amount is clamped to what is still owed, so the
  /// booking can never be over-paid and the dues view stops
  /// showing money that was already collected. The status is
  /// untouched — the caller owns the status transition
  /// (handover → 'active', return → 'completed').
  Future<BookingEntity> recordBalanceCollected({
    required String bookingId,
    required int amount,
    String? transactionId,
    String? paymentProofUrl,
    String? paymentMethod,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    final collected = amount.clamp(0, existing.remainingBalance);
    if (collected <= 0) return existing;
    final cleanTid = transactionId?.trim();
    final cleanProof = paymentProofUrl?.trim();
    final updated = existing.copyWith(
      advancePaid: existing.advancePaid + collected,
      transactionId: (cleanTid != null && cleanTid.isNotEmpty)
          ? cleanTid
          : existing.transactionId,
      paymentProofUrl: (cleanProof != null && cleanProof.isNotEmpty)
          ? cleanProof
          : existing.paymentProofUrl,
      advancePaymentMethod: (paymentMethod != null && paymentMethod.isNotEmpty)
          ? paymentMethod
          : existing.advancePaymentMethod,
    );
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[bookingId] = model;

    final fields = <String, dynamic>{
      'totalAmount': updated.totalAmount,
      'advancePaid': updated.advancePaid,
      'remainingBalance': updated.remainingBalance,
      if (cleanTid != null && cleanTid.isNotEmpty) 'transactionId': cleanTid,
      if (cleanProof != null && cleanProof.isNotEmpty)
        'paymentProofUrl': cleanProof,
      if (paymentMethod != null && paymentMethod.isNotEmpty)
        'advancePaymentMethod': paymentMethod,
    };
    final written = await _writeBookingDoc(bookingId, fields);
    if (!written) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    } else {
      await _syncBookedSlot(model);
    }
    _notifyBookingChanged();
    return model;
  }

  /// Reduces [totalAmount] (and recomputes [remainingBalance]) when a
  /// per-km trip drove fewer km than estimated (`refundDue > 0`).
  Future<BookingEntity> recordFareReduction({
    required String bookingId,
    required int reduction,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) throw Exception('Booking not found: $bookingId');
    final drop = reduction.clamp(0, existing.totalAmount);
    if (drop <= 0) return existing;
    final newTotal = existing.totalAmount - drop;
    final updated = existing.copyWith(
      totalAmount: newTotal,
    );
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[bookingId] = model;
    final fields = <String, dynamic>{
      'totalAmount': model.totalAmount,
      'remainingBalance': model.remainingBalance,
    };
    if (!await _writeBookingDoc(bookingId, fields)) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    } else {
      await _syncBookedSlot(model);
    }
    _notifyBookingChanged();
    return model;
  }

  /// Per-km extra fare (2026-11-20): the actual-km fare above the
  /// booked estimate, settled at return. The trip's fare genuinely
  /// grew, so the extra is added to [totalAmount] and the part
  /// collected at return is added to [advancePaid] — the
  /// uncollected remainder then sits in [remainingBalance] and
  /// shows in the dues list (a completed booking with a balance
  /// still due) until it is collected later. Clamped: collected ≤
  /// extraDue, remainder ≥ 0, so a collected amount can never
  /// also sit in dues. The status is untouched — the caller owns
  /// the status transition. Not best-effort: a failure throws so
  /// the remainder is never silently dropped (unlike the ledger
  /// post, which is best-effort by convention).
  Future<BookingEntity> recordExtraFare({
    required String bookingId,
    required int extraDue,
    required int collected,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    final due = extraDue.clamp(0, 1 << 30);
    if (due <= 0) return existing;
    final paid = collected.clamp(0, due);
    final updated = existing.copyWith(
      totalAmount: existing.totalAmount + due,
      advancePaid: existing.advancePaid + paid,
    );
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[bookingId] = model;

    final fields = <String, dynamic>{
      'totalAmount': updated.totalAmount,
      'advancePaid': updated.advancePaid,
      'remainingBalance': updated.remainingBalance,
    };
    final written = await _writeBookingDoc(bookingId, fields);
    if (!written) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    } else {
      await _syncBookedSlot(model);
    }
    _notifyBookingChanged();
    return model;
  }

  Future<BookingEntity?> getBookingById(String bookingId) async {
    final fs = _resolvedFirestore;
    if (fs != null) {
      try {
        final doc = await fs.collection('bookings').doc(bookingId).get();
        if (doc.exists && doc.data() != null) {
          final model = BookingModel.fromMap(doc.data()!, doc.id);
          _inMemoryFallback[bookingId] = model;
          return await _applyPendingUpdates(model);
        }
      } catch (_) {}
    }
    // Phase B (B1): a booking that only exists in the queue
    // (created offline, not yet synced) is still readable.
    final queue = syncQueue;
    if (queue != null) {
      final entry = await queue.entryFor('booking_create', bookingId);
      if (entry != null) {
        try {
          final model = BookingModel.fromMap(
              Map<String, dynamic>.from(entry.payload), bookingId);
          return await _applyPendingUpdates(model);
        } catch (_) {}
      }
    }
    final cached = _inMemoryFallback[bookingId];
    if (cached == null) return null;
    return _applyPendingUpdates(cached);
  }

  Stream<BookingEntity?> streamBooking(String bookingId) {
    final fs = _resolvedFirestore;
    if (fs != null) {
      return fs.collection('bookings').doc(bookingId).snapshots().map((doc) {
        if (doc.exists && doc.data() != null) {
          return BookingModel.fromMap(doc.data()!, doc.id);
        }
        return _inMemoryFallback[bookingId];
      });
    }
    return _liveFallback(() => _inMemoryFallback[bookingId]);
  }

  /// Phase C (C3): the live bookings of one shop, for the Requests
  /// tab badge — same source as the dashboard KPI
  /// (`getShopBookings`, waiting = 'requested' or
  /// 'payment_submitted'). Firestore snapshots when available; the
  /// in-memory fallback list when offline or in tests (no Firebase
  /// app), so the badge hides instead of throwing.
  ///
  /// Shop-id mismatch (2026-11-15, rulebook D12): the owner signs in
  /// with the bare UID while customer bookings carry the shop
  /// DOCUMENT id (`shop_<uid>`), so the query matches every
  /// candidate id — the same resolution the fleet layer already
  /// uses. Async generator: the candidates resolve before the
  /// snapshots subscription starts.
  Stream<List<BookingEntity>> streamShopBookings(String shopId) async* {
    final ids = await candidateShopIds(_resolvedFirestore, shopId);
    final fs = _resolvedFirestore;
    if (fs != null) {
      yield* fs
          .collection('bookings')
          .where('shopId', whereIn: ids)
          .snapshots()
          .map((snap) => snap.docs
              .map((d) => BookingModel.fromMap(d.data(), d.id))
              .toList());
      return;
    }
    yield* _liveFallback(() => _inMemoryFallback.values
        .where((b) => ids.contains(b.shopId))
        .toList());
  }

  /// CU-M11: the live bookings of one customer, for the Bookings tab
  /// badge — same pattern as [streamShopBookings]: Firestore
  /// snapshots when available; the in-memory fallback list when
  /// offline or in tests (no Firebase app), so the badge hides
  /// instead of throwing.
  Stream<List<BookingEntity>> streamCustomerBookings(String customerId) {
    final fs = _resolvedFirestore;
    if (fs != null) {
      return fs
          .collection('bookings')
          .where('customerId', isEqualTo: customerId)
          .snapshots()
          .map((snap) => snap.docs
              .map((d) => BookingModel.fromMap(d.data(), d.id))
              .toList());
    }
    return _liveFallback(() => _inMemoryFallback.values
        .where((b) => b.customerId == customerId)
        .toList());
  }

  /// Live single-booking stream so detail / active-trip screens immediately
  /// reflect direct owner extensions, return-time shifts, and status changes.
  Stream<BookingEntity?> streamBookingById(String bookingId) {
    final fs = _resolvedFirestore;
    if (fs != null && bookingId.isNotEmpty) {
      return fs
          .collection('bookings')
          .doc(bookingId)
          .snapshots()
          .map((snap) {
        final data = snap.data();
        if (!snap.exists || data == null) return null;
        return BookingModel.fromMap(data, snap.id);
      });
    }
    return _liveFallback(() => _inMemoryFallback[bookingId]);
  }

  /// Writes a PII-free availability slot to `vehicle_booked_slots/{id}`
  /// so customers can query vehicle calendar availability without
  /// needing read access to other customers' private `bookings` docs.
  Future<void> _syncBookedSlot(BookingModel model) async {
    final fs = _resolvedFirestore;
    if (fs == null || model.vehicleId.isEmpty) return;
    try {
      await fs.collection('vehicle_booked_slots').doc(model.bookingId).set({
        'bookingId': model.bookingId,
        'vehicleId': model.vehicleId,
        'shopId': model.shopId,
        'pickupTime': model.pickupTime.toIso8601String(),
        'returnTime': model.returnTime.toIso8601String(),
        'status': model.status,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Live bookings of one vehicle, for the per-vehicle calendar and
  /// the booking picker's blocked days — reads PII-free
  /// `vehicle_booked_slots` (works under production Firestore rules
  /// for customers) and falls back to `bookings` / in-memory.
  Stream<List<BookingEntity>> streamVehicleBookings(String vehicleId) {
    final fs = _resolvedFirestore;
    if (fs != null) {
      return fs
          .collection('vehicle_booked_slots')
          .where('vehicleId', isEqualTo: vehicleId)
          .snapshots()
          .map((snap) => snap.docs
              .map((d) => BookingModel.fromMap(d.data(), d.id))
              .toList());
    }
    return _liveFallback(() => _inMemoryFallback.values
        .where((b) => b.vehicleId == vehicleId)
        .toList());
  }

  Future<List<BookingEntity>> getCustomerBookings(String customerId) async {
    final fs = _resolvedFirestore;
    if (fs != null) {
      try {
        final snap = await fs
            .collection('bookings')
            .where('customerId', isEqualTo: customerId)
            .get();
        if (snap.docs.isNotEmpty) {
          final list = snap.docs
              .map((d) => BookingModel.fromMap(d.data(), d.id))
              .toList();
          return await _mergePendingInto(list, customerId: customerId);
        }
      } catch (_) {}
    }
    final list = _inMemoryFallback.values
        .where((b) => b.customerId == customerId)
        .toList();
    return _mergePendingInto(list, customerId: customerId);
  }

  Future<List<BookingEntity>> getShopBookings(String shopId) async {
    // Shop-id mismatch (2026-11-15, rulebook D12): match every
    // candidate id, like [streamShopBookings] — customer bookings
    // carry the shop document id, walk-ins the bare UID.
    final ids = await candidateShopIds(_resolvedFirestore, shopId);
    final fs = _resolvedFirestore;
    if (fs != null) {
      try {
        final snap = await fs
            .collection('bookings')
            .where('shopId', whereIn: ids)
            .get();
        if (snap.docs.isNotEmpty) {
          final list = snap.docs
              .map((d) => BookingModel.fromMap(d.data(), d.id))
              .toList();
          return await _mergePendingInto(list, shopIds: ids.toSet());
        }
      } catch (_) {}
    }
    final list =
        _inMemoryFallback.values.where((b) => ids.contains(b.shopId)).toList();
    return _mergePendingInto(list, shopIds: ids.toSet());
  }

  /// Phase B (B3): all bookings of one vehicle, for the availability
  /// calendar. Firestore first, in-memory fallback when offline.
  /// Cancelled and rejected bookings do not block the calendar.
  Future<List<BookingEntity>> getVehicleBookings(String vehicleId) async {
    final fs = _resolvedFirestore;
    if (fs != null) {
      try {
        final slotSnap = await fs
            .collection('vehicle_booked_slots')
            .where('vehicleId', isEqualTo: vehicleId)
            .get();
        if (slotSnap.docs.isNotEmpty) {
          final list = slotSnap.docs
              .map((d) => BookingModel.fromMap(d.data(), d.id))
              .toList();
          return await _mergePendingInto(list, vehicleId: vehicleId);
        }
      } catch (_) {}
      try {
        final snap = await fs
            .collection('bookings')
            .where('vehicleId', isEqualTo: vehicleId)
            .get();
        if (snap.docs.isNotEmpty) {
          final list = snap.docs
              .map((d) => BookingModel.fromMap(d.data(), d.id))
              .toList();
          return await _mergePendingInto(list, vehicleId: vehicleId);
        }
      } catch (_) {}
    }
    final list = _inMemoryFallback.values
        .where((b) =>
            b.vehicleId == vehicleId &&
            b.status != 'cancelled' &&
            b.status != 'rejected')
        .toList();
    return _mergePendingInto(list, vehicleId: vehicleId);
  }

  /// Online customer requests an extension on an active booking.
  Future<BookingEntity> requestBookingExtension({
    required String bookingId,
    required BookingExtensionEntity request,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    if (existing.status != 'active') {
      throw StateError(
        'Only active bookings can be extended (current status: ${existing.status}).',
      );
    }
    final pending = request.copyWith(status: 'pending');
    final updated = existing.copyWith(pendingExtension: pending);
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[bookingId] = model;
    final fields = <String, dynamic>{'pendingExtension': pending.toMap()};
    final written = await _writeBookingDoc(bookingId, fields);
    if (!written) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    }
    await _notify(
      shopId: existing.shopId,
      title: 'Extension requested',
      body:
          '${existing.customerName ?? 'Customer'} requested ${pending.summaryLabel} (+Rs. ${formatRs(pending.extraAmountPkr)}) on #$bookingId.',
      type: 'extension_requested',
      bookingId: bookingId,
    );
    _notifyBookingChanged();
    return model;
  }

  /// Owner approves a customer's pending extension request (with optional
  /// fare override and optional immediate payment collection).
  Future<BookingEntity> approveBookingExtension({
    required String bookingId,
    int? overrideExtraAmountPkr,
    int paidNow = 0,
    String? paymentMethod,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    final pending = existing.pendingExtension;
    if (existing.status != 'active' || pending == null) {
      throw StateError('No pending extension to approve on $bookingId.');
    }
    final extra = (overrideExtraAmountPkr ?? pending.extraAmountPkr)
        .clamp(0, 1 << 30);
    final approved = pending.copyWith(
      extraAmountPkr: extra,
      status: 'approved',
      decidedAt: DateTime.now(),
    );
    return _applyExtension(
      existing: existing,
      applied: approved,
      paidNow: paidNow,
      paymentMethod: paymentMethod,
    );
  }

  /// Owner declines a customer's pending extension request.
  Future<BookingEntity> rejectBookingExtension({
    required String bookingId,
    String? reason,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    final updated = existing.copyWith(clearPendingExtension: true);
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[bookingId] = model;
    final fields = <String, dynamic>{'pendingExtension': null};
    final written = await _writeBookingDoc(bookingId, fields);
    if (!written) {
      await _queueWrite('booking_update', bookingId, {'fields': fields});
    }
    await _notifyCustomer(
      booking: model,
      title: 'Extension request declined',
      body:
          '${existing.shopName ?? 'Showroom'} declined your extension for #$bookingId${reason != null && reason.isNotEmpty ? ': $reason' : '.'}',
      type: 'extension_rejected',
    );
    _notifyBookingChanged();
    return model;
  }

  /// Owner directly extends any active booking (Online or Walk-In)
  /// by hours, days, or package.
  Future<BookingEntity> extendBookingByOwner({
    required String bookingId,
    required BookingExtensionEntity extension,
    int paidNow = 0,
    String? paymentMethod,
  }) async {
    final existing = await getBookingById(bookingId);
    if (existing == null) {
      throw Exception('Booking not found: $bookingId');
    }
    if (existing.status != 'active') {
      throw StateError(
        'Only active bookings can be extended (current status: ${existing.status}).',
      );
    }
    final applied = extension.copyWith(
      status: 'approved',
      decidedAt: DateTime.now(),
    );
    return _applyExtension(
      existing: existing,
      applied: applied,
      paidNow: paidNow,
      paymentMethod: paymentMethod,
    );
  }

  Future<BookingEntity> _applyExtension({
    required BookingEntity existing,
    required BookingExtensionEntity applied,
    required int paidNow,
    String? paymentMethod,
  }) async {
    final vehicleBookings = await getVehicleBookings(existing.vehicleId);
    final conflict = BookingExtensionCalculator.findConflict(
      current: existing,
      newReturnTime: applied.newReturnTime,
      shopBookings: vehicleBookings,
    );
    if (conflict != null) {
      throw StateError(
        'Cannot extend: vehicle is already booked by #${conflict.bookingId} during that period.',
      );
    }
    final newTotal = existing.totalAmount + applied.extraAmountPkr;
    final clampedPaid = paidNow.clamp(0, newTotal - existing.advancePaid);
    final newPaid = existing.advancePaid + clampedPaid;
    final updatedExtensions = [...existing.extensions, applied];
    final updated = existing.copyWith(
      returnTime: applied.newReturnTime,
      totalAmount: newTotal,
      advancePaid: newPaid,
      clearPendingExtension: true,
      extensions: updatedExtensions,
    );
    final model = BookingModel.fromEntity(updated);
    _inMemoryFallback[existing.bookingId] = model;
    final fields = <String, dynamic>{
      'returnTime': applied.newReturnTime.toIso8601String(),
      'totalAmount': newTotal,
      'advancePaid': newPaid,
      'remainingBalance': model.remainingBalance,
      'pendingExtension': null,
      'extensions': updatedExtensions.map((e) => e.toMap()).toList(),
    };
    final written = await _writeBookingDoc(existing.bookingId, fields);
    if (!written) {
      await _queueWrite('booking_update', existing.bookingId, {'fields': fields});
    } else {
      await _syncBookedSlot(model);
    }
    if (clampedPaid > 0 && ledgerService != null) {
      try {
        await ledgerService!.postOnce(
          booking: model,
          event: 'ext-${DateTime.now().millisecondsSinceEpoch}',
          kind: 'income',
          category: 'rent',
          amount: clampedPaid,
          paymentMethod: paymentMethod ?? 'cash',
          note:
              'Extension payment (${applied.summaryLabel}) for ${existing.bookingId}',
        );
      } catch (_) {}
    }
    await _notifyCustomer(
      booking: model,
      title: 'Booking extended',
      body:
          'Booking #${existing.bookingId} extended by ${applied.summaryLabel} (+Rs. ${formatRs(applied.extraAmountPkr)}).',
      type: 'extension_approved',
    );
    _notifyBookingChanged();
    return model;
  }
}
