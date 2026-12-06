import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/widgets/app_feedback.dart';
import '../../../../core/widgets/app_state_views.dart';
import '../../../../core/widgets/minimal_app_bar.dart';
import '../../../bookings/data/datasources/booking_remote_data_source.dart';
import '../../../bookings/domain/entities/booking_entity.dart';
import '../../../handover/data/datasources/final_invoice_pdf_generator.dart';
import '../widgets/operations/final_invoice_body.dart';

/// Shared Owner + Customer screen displaying the **Final Settlement Invoice**
/// for a completed booking, with one-tap Print/Download PDF and Share PDF.
class BookingFinalInvoiceView extends StatefulWidget {
  final BookingEntity booking;
  final VoidCallback? onBack;

  const BookingFinalInvoiceView({
    super.key,
    required this.booking,
    this.onBack,
  });

  @override
  State<BookingFinalInvoiceView> createState() =>
      _BookingFinalInvoiceViewState();
}

class _BookingFinalInvoiceViewState extends State<BookingFinalInvoiceView> {
  late BookingEntity _booking;
  Map<String, dynamic>? _settlement;
  String _shopName = '';
  bool _loading = true;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _booking = widget.booking;
    _shopName = widget.booking.shopName?.trim().isNotEmpty == true
        ? widget.booking.shopName!.trim()
        : 'RentalHub Showroom';
    _loadData();
  }

  Future<void> _loadData() async {
    BookingEntity latest = _booking;
    Map<String, dynamic>? settlement;
    String shopName = _shopName;

    try {
      if (sl.isRegistered<BookingRemoteDataSource>()) {
        final fetched =
            await sl<BookingRemoteDataSource>().getBookingById(_booking.bookingId);
        if (fetched != null) latest = fetched;
      }
    } catch (_) {}

    try {
      final snap = await FirebaseFirestore.instance
          .collection('return_settlements')
          .doc(_booking.bookingId)
          .get();
      if (snap.exists) {
        settlement = snap.data();
      }
    } catch (_) {}

    if ((latest.shopName ?? '').trim().isNotEmpty) {
      shopName = latest.shopName!.trim();
    } else {
      try {
        final shopSnap = await FirebaseFirestore.instance
            .collection('shops')
            .doc(latest.shopId)
            .get();
        final resolved = shopSnap.data()?['shopName']?.toString().trim();
        if (resolved != null && resolved.isNotEmpty) {
          shopName = resolved;
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _booking = latest;
      _settlement = settlement;
      _shopName = shopName;
      _loading = false;
    });
  }

  FinalInvoiceData get _invoiceData => FinalInvoiceData(
        booking: _booking,
        shopName: _shopName,
        settlement: _settlement,
      );

  Future<Uint8List?> _buildPdfBytes() async {
    try {
      return await FinalInvoicePdfGenerator.generateInvoicePdf(_invoiceData);
    } catch (e) {
      if (mounted) {
        AppFeedback.showError(context, 'Could not generate invoice PDF.');
      }
      return null;
    }
  }

  Future<void> _printOrDownload() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _buildPdfBytes();
      if (bytes == null || !mounted) return;
      await Printing.layoutPdf(
        name: 'invoice-${_booking.bookingId}.pdf',
        onLayout: (_) async => bytes,
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _buildPdfBytes();
      if (bytes == null || !mounted) return;
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'invoice-${_booking.bookingId}.pdf',
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            MinimalAppBar(
              title: 'Final Settlement Invoice',
              subtitle: '#${_booking.bookingId}',
              onBack: widget.onBack,
            ),
            Expanded(
              child: _loading
                  ? const AppLoadingState()
                  : FinalInvoiceBody(data: _invoiceData),
            ),
            if (!_loading)
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                decoration: BoxDecoration(
                  color: cs.surface,
                  border: Border(
                    top: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _exporting ? null : _sharePdf,
                        icon: const Icon(Icons.share_outlined, size: 18),
                        label: const Text('Share PDF'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _exporting ? null : _printOrDownload,
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Download / Print'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
