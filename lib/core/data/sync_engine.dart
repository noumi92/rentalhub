import 'dart:async';

import '../network/connectivity_service.dart';
import 'offline_sync_queue.dart';
import 'sync_queue_entry.dart';

/// A sync handler drains one queue entry. Returns true when the
/// entry's work is confirmed on the server (the entry is removed),
/// false when it failed (the entry stays queued with backoff).
/// Handlers may update the entry (via [SyncEngine.updateEntry]) to
/// record completed steps — e.g. an uploaded file's URL — so a retry
/// resumes instead of repeating the step.
typedef SyncHandler = Future<bool> Function(
  SyncQueueEntry entry,
  SyncEngine engine,
);

/// Phase B (B3): the drain engine for [OfflineSyncQueue].
///
/// One drain at a time (the [_draining] guard makes the
/// offline → online trigger idempotent: firing twice syncs nothing
/// the second time), FIFO order, exponential backoff per entry
/// (1s → 5s → 30s → 5 min → 30 min; after the 5th attempt the entry
/// is exhausted — parked as failed, never retried again, and it
/// leaves the queue only via user Retry or Discard on the sync
/// details screen (Phone-test #4). Entries whose kind has no
/// registered handler are parked the same way instead of being
/// silently skipped forever.
class SyncEngine {
  final OfflineSyncQueue queue;

  final Map<String, SyncHandler> _handlers = {};
  StreamSubscription<bool>? _connectivitySub;
  StreamSubscription<void>? _queueSub;
  Timer? _enqueueDebounceTimer;
  Duration _enqueueDebounce = drainOnEnqueueDebounce;
  ConnectivityService? _connectivity;
  bool _drainRequested = false;
  bool _draining = false;

  /// Delay between a queue change and the drain it triggers.
  /// Long enough for a burst of enqueues (e.g. several handover
  /// files) to coalesce into one drain pass. It is deliberately
  /// shorter than the smallest backoff step (1s): the drain's own
  /// mutations fire [OfflineSyncQueue.changes] too, and a follow-up
  /// drain must run while a failed entry's backoff is still in the
  /// future — otherwise it would re-fire the handler immediately.
  /// The fresh-entry check below is what actually stops the
  /// self-trigger; the short debounce is the belt to its braces.
  static const Duration drainOnEnqueueDebounce =
      Duration(milliseconds: 500);

  SyncEngine({required this.queue});

  /// Backoff after [attempts] failures (attempts is 1-based here).
  static Duration backoffForAttempt(int attempts) {
    const steps = [
      Duration(seconds: 1),
      Duration(seconds: 5),
      Duration(seconds: 30),
      Duration(minutes: 5),
      Duration(minutes: 30),
    ];
    if (attempts <= 0) return Duration.zero;
    if (attempts > steps.length) return const Duration(hours: 1);
    return steps[attempts - 1];
  }

  void registerHandler(String kind, SyncHandler handler) {
    _handlers[kind] = handler;
  }

  bool get hasHandlerForKind => _handlers.isNotEmpty;

  /// Starts the B2 auto-sync trigger: every offline → online
  /// transition drains the queue. Safe to call twice.
  void startAutoSync(ConnectivityService connectivity) {
    _connectivitySub ??= connectivity.onlineStream.listen((online) {
      if (online) unawaited(drain());
    });
  }

  /// Drain-on-enqueue: a new entry drains while the device is
  /// already online, instead of sitting queued until the next
  /// restart, connectivity toggle, or manual Retry. Before this,
  /// an upload that failed for a server reason while online (e.g.
  /// a payment proof whose cPanel upload errored) queued and then
  /// never retried — the banner stuck on "N changes pending sync"
  /// and the booking was never marked submitted.
  ///
  /// How it stays safe:
  /// * Debounced — a burst of enqueues coalesces into one drain.
  /// * Only a never-attempted entry schedules a drain. The drain's
  ///   own mutations (remove on success, backoff update on failure)
  ///   fire [OfflineSyncQueue.changes] too, but a removed entry is
  ///   gone and a failed one carries attempts > 0 / a nextRetryAt,
  ///   so neither schedules a follow-up drain. A failing handler is
  ///   therefore invoked once per enqueue burst, then backoff
  ///   governs — no retry storm.
  /// * A drain already running is never re-entered: if the timer
  ///   fires mid-drain it re-arms, so an entry enqueued during the
  ///   drain is picked up after it ends instead of being lost.
  /// * Only drains when [ConnectivityService.isOnline] is true at
  ///   fire time. Offline enqueues wait for the offline → online
  ///   transition ([startAutoSync]) as before.
  /// Safe to call twice.
  void startDrainOnEnqueue(
    ConnectivityService connectivity, {
    Duration debounce = drainOnEnqueueDebounce,
  }) {
    _connectivity = connectivity;
    _enqueueDebounce = debounce;
    _queueSub ??= queue.changes.listen((_) {
      unawaited(_maybeScheduleDrainOnEnqueue());
    });
  }

  Future<void> _maybeScheduleDrainOnEnqueue() async {
    if (_drainRequested) return;
    final entries = await queue.pendingEntries();
    // Re-check after the await: a concurrent check may have
    // scheduled already while this one was reading the queue.
    if (_drainRequested) return;
    final hasFresh = entries
        .any((e) => e.attempts == 0 && e.nextRetryAt == null);
    if (!hasFresh) return;
    _drainRequested = true;
    _enqueueDebounceTimer =
        Timer(_enqueueDebounce, _onEnqueueDebounceElapsed);
  }

  void _onEnqueueDebounceElapsed() {
    _enqueueDebounceTimer = null;
    if (_draining) {
      // The running drain snapshotted before the newest entry
      // arrived; re-arm so it is drained after the drain ends
      // instead of being silently skipped.
      _enqueueDebounceTimer =
          Timer(_enqueueDebounce, _onEnqueueDebounceElapsed);
      return;
    }
    _drainRequested = false;
    if (_connectivity?.isOnline ?? true) {
      unawaited(drain());
    }
  }

  Future<void> updateEntry(SyncQueueEntry entry) =>
      queue.updateEntry(entry);

  /// Phone-test #4: user-initiated retry from the sync details
  /// screen — resets the attempts/backoff so the entry drains again.
  Future<void> retryEntry(SyncQueueEntry entry) async {
    await queue.updateEntry(entry.copyWith(
      attempts: 0,
      clearNextRetryAt: true,
      clearLastError: true,
    ));
    await drain();
  }

  /// Phone-test #4: user-initiated discard from the sync details
  /// screen — the only other way a parked entry leaves the queue.
  Future<void> discardEntry(String id) => queue.remove(id);

  /// Drains every due entry once, FIFO. Returns how many entries
  /// were confirmed synced. Never throws — a handler failure is
  /// recorded on the entry, not raised. Exhausted entries are
  /// parked: their handler is never called again.
  Future<int> drain() async {
    if (_draining) return 0;
    _draining = true;
    var synced = 0;
    try {
      final now = DateTime.now();
      final entries = await queue.pendingEntries();
      for (final entry in entries) {
        // Phone-test #4: exhausted entries are parked as failed —
        // never call their handler again (the old code retried them
        // hourly forever and the banner counted them as pending).
        if (entry.isExhausted) {
          continue;
        }
        if (entry.nextRetryAt != null && entry.nextRetryAt!.isAfter(now)) {
          continue;
        }
        final handler = _handlers[entry.kind];
        // Phone-test #4: an entry whose kind has no registered
        // handler used to be skipped silently forever. Park it as
        // failed instead, so it shows up on the details screen and
        // can be retried (once a handler exists) or discarded.
        if (handler == null) {
          await _recordFailure(
            entry,
            'No sync handler registered for kind "${entry.kind}"',
          );
          continue;
        }
        bool ok = false;
        try {
          ok = await handler(entry, this);
        } catch (e) {
          // Re-read the entry: the handler may have recorded
          // completed steps (e.g. an uploaded file's URL) before
          // failing, and that progress must survive the failure.
          final latest = await _freshEntry(entry.id) ?? entry;
          await _recordFailure(latest, e.toString());
          continue;
        }
        if (ok) {
          await queue.remove(entry.id);
          synced++;
        } else {
          final latest = await _freshEntry(entry.id) ?? entry;
          await _recordFailure(latest, 'handler reported failure');
        }
      }
    } finally {
      _draining = false;
    }
    return synced;
  }

  Future<SyncQueueEntry?> _freshEntry(String id) async {
    final entries = await queue.pendingEntries();
    final found = entries.where((e) => e.id == id);
    return found.isEmpty ? null : found.first;
  }

  Future<void> _recordFailure(SyncQueueEntry entry, String error) async {
    final attempts = entry.attempts + 1;
    final nextRetry = DateTime.now().add(backoffForAttempt(attempts));
    await queue.updateEntry(entry.copyWith(
      attempts: attempts,
      nextRetryAt: nextRetry,
      lastError: error,
    ));
  }

  /// Idempotent — safe to call twice. (In the app the engine is an
  /// app-lifetime singleton and dispose is never called; tests call
  /// it to stop the drain-on-enqueue subscription between cases.)
  Future<void> dispose() async {
    _enqueueDebounceTimer?.cancel();
    _enqueueDebounceTimer = null;
    _drainRequested = false;
    await _queueSub?.cancel();
    _queueSub = null;
    await _connectivitySub?.cancel();
    _connectivitySub = null;
  }
}
