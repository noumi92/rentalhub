import 'dart:math' show cos, pi, sin;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;

import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/widgets/app_map_tile_layer.dart';
import '../../../domain/entities/shop_entity.dart';
import '../../../../../l10n/app_localizations.dart';
import 'shops_filter_logic.dart';

/// The Shops tab map canvas: one OpenStreetMap canvas, no API key,
/// initial viewport the whole of Pakistan. Pins only for shops with a
/// real stored location ([ShopEntity.hasRealLocation]) — shops without
/// one appear in the list, never at an invented coordinate. Verified
/// pins are orange, unverified pins amber, and every pin carries its
/// verification status as text — a shop's status must be readable on
/// the map, not only on the list card.
///
/// The "you are here" pin is DRAGGABLE: dragging it calls
/// [onUserPointChanged] live (the map re-sorts nearby shops from the
/// new point) and [onUserPointChangeEnd] once on release. Shop pins
/// stay FIXED — they are tap-only and never move.
///
/// The drag wins the gesture arena with an [EagerGestureRecognizer]:
/// flutter_map's own scale recogniser is an ancestor of the markers
/// and claims a plain pan first, so a [GestureDetector] on the pin
/// never sees the drag. The eager recogniser claims on pointer down,
/// the map never pans, and a [Listener] tracks the raw moves.
/// Offline the canvas says so honestly instead of broken tiles.
class ShopsMapCanvas extends StatefulWidget {
  const ShopsMapCanvas({
    super.key,
    required this.mapController,
    required this.shops,
    required this.isOnline,
    required this.onShopSelected,
    this.initialCenter = pakistanCenter,
    this.initialZoom = pakistanZoom,
    this.userPoint,
    this.onUserPointChanged,
    this.onUserPointChangeEnd,
    this.onMapTap,
    // CU-m11: the "nearby" radius, in km — the canvas draws the
    // matching circle around the user pin. Null = no circle.
    this.radiusKm,
    this.selectedShopId,
  });

  /// Whole-Pakistan viewport: bounds roughly lat 23.5–37.5,
  /// lng 61–75.5, centre (30.5, 68.25).
  static const pakistanCenter = ll.LatLng(30.5, 68.25);
  static const pakistanZoom = 5.0;

  final MapController mapController;

  /// Already city/verification-filtered shops; only the ones with a
  /// real stored location get a pin.
  final List<ShopEntity> shops;
  final bool isOnline;
  final ValueChanged<ShopEntity> onShopSelected;
  final ll.LatLng initialCenter;
  final double initialZoom;

  /// The draggable "you are here" pin, or null for no pin.
  final ll.LatLng? userPoint;

  /// Live position while the user pin is dragged.
  final ValueChanged<ll.LatLng>? onUserPointChanged;

  /// Once, when the user pin drag ends.
  final ValueChanged<ll.LatLng>? onUserPointChangeEnd;

  /// Called when the user taps empty map space (e.g. to dismiss preview).
  final VoidCallback? onMapTap;

  /// CU-m11: the "nearby" radius in km, drawn as a circle around the
  /// user pin. Null draws no circle.
  final double? radiusKm;
  final String? selectedShopId;

  @override
  State<ShopsMapCanvas> createState() => _ShopsMapCanvasState();
}

class _ShopsMapCanvasState extends State<ShopsMapCanvas> {
  bool _draggingPin = false;

  /// The pin's live position mid-drag, so successive moves
  /// accumulate even before the parent rebuilds with the new point.
  ll.LatLng? _dragPoint;

  void _endDrag() {
    if (!_draggingPin) return;
    final point = _dragPoint ?? widget.userPoint;
    setState(() {
      _draggingPin = false;
      _dragPoint = null;
    });
    if (point != null) widget.onUserPointChangeEnd?.call(point);
  }

  /// The dragged point for a finger move: the pin's current screen
  /// offset plus the move delta, back to coordinates. Delta-based,
  /// so no RenderBox/GlobalKey is needed.
  ll.LatLng _draggedPoint(Offset delta) {
    final camera = widget.mapController.camera;
    final current = _dragPoint ?? widget.userPoint!;
    return camera.screenOffsetToLatLng(
      camera.latLngToScreenOffset(current) + delta,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (!widget.isOnline) {
      return Container(
        width: double.infinity,
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.map_outlined, size: 48),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                l10n.shops_mapOffline,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      );
    }
    final pinnable =
        widget.shops.where((s) => s.hasRealLocation).toList();
    final userPoint = _dragPoint ?? widget.userPoint;
    return FlutterMap(
      mapController: widget.mapController,
      options: MapOptions(
        initialCenter: widget.initialCenter,
        initialZoom: widget.initialZoom,
        minZoom: 4.0,
        maxZoom: 18.0,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onTap: (_, __) => widget.onMapTap?.call(),
      ),
      children: [
        const AppMapTileLayer(),
        // CU-m11: the radius circle around the user pin, so "nearby"
        // means something visible on the map.
        if (widget.radiusKm != null && userPoint != null)
          CircleLayer(
            circles: [
              CircleMarker(
                point: userPoint,
                radius: widget.radiusKm! * 1000,
                useRadiusInMeter: true,
                color: AppColors.secondary.withValues(alpha: 0.10),
                borderColor: AppColors.secondary,
                borderStrokeWidth: 1.5,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            ..._buildShopMarkers(context, l10n, pinnable),
            if (userPoint != null)
              Marker(
                point: userPoint,
                width: 48,
                height: 48,
                child: Semantics(
                  button: true,
                  label: l10n.homeMyLiveLocation,
                  hint: l10n.locationCenterPin,
                  child: RawGestureDetector(
                    gestures: <Type, GestureRecognizerFactory>{
                      EagerGestureRecognizer:
                          GestureRecognizerFactoryWithHandlers<
                              EagerGestureRecognizer>(
                        () => EagerGestureRecognizer(),
                        (EagerGestureRecognizer instance) {},
                      ),
                    },
                    child: Listener(
                      onPointerDown: (_) {
                        if (widget.onUserPointChanged == null) return;
                        _draggingPin = true;
                      },
                      onPointerMove: (event) {
                        if (!_draggingPin) return;
                        final next = _draggedPoint(event.delta);
                        setState(() => _dragPoint = next);
                        widget.onUserPointChanged!(next);
                      },
                      onPointerUp: (_) => _endDrag(),
                      onPointerCancel: (_) => _endDrag(),
                      child: Center(
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.primary,
                            border:
                                Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.my_location_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const AppOsmAttribution(alignment: Alignment.topLeft),
      ],
    );
  }

  /// Separates co-located shops that share identical coordinates (within ~11m)
  /// into a small radial cluster (~45m) so every shop icon stays visible and
  /// tappable on the map, and renders clean icon-only markers (name & details
  /// appear in the preview card when tapped).
  List<Marker> _buildShopMarkers(
    BuildContext context,
    AppLocalizations l10n,
    List<ShopEntity> pinnable,
  ) {
    final groups = <String, List<ShopEntity>>{};
    for (final s in pinnable) {
      final key =
          '${(s.geoLocation.latitude * 10000).round()}_${(s.geoLocation.longitude * 10000).round()}';
      groups.putIfAbsent(key, () => []).add(s);
    }

    final markers = <Marker>[];
    for (final group in groups.values) {
      for (var i = 0; i < group.length; i++) {
        final shop = group[i];
        var lat = shop.geoLocation.latitude;
        var lng = shop.geoLocation.longitude;
        if (group.length > 1) {
          final angle = (2 * pi * i) / group.length;
          const offsetDeg = 0.00045;
          lat += offsetDeg * sin(angle);
          lng += offsetDeg * cos(angle);
        }
        final verified = isShopVerified(shop);
        final selected = widget.selectedShopId == shop.shopId;
        final pinColor = verified
            ? AppColors.orangeFill
            : AppColors.warningOnContainer;

        markers.add(
          Marker(
            point: ll.LatLng(lat, lng),
            width: selected ? 52 : 44,
            height: selected ? 52 : 44,
            alignment: Alignment.center,
            child: Semantics(
              button: true,
              label:
                  '${l10n.mapShowShop(shop.shopName)}, ${verified ? l10n.verified : l10n.shops_unverified}${shop.hasRealDistance ? ', ${shop.distanceKm.toStringAsFixed(1)} km' : ''}',
              child: GestureDetector(
                key: ValueKey('shop_pin_${shop.shopId}'),
                onTap: () => widget.onShopSelected(shop),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: selected ? 46 : 38,
                  height: selected ? 46 : 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? AppColors.primary : pinColor,
                    border: Border.all(
                      color: Colors.white,
                      width: selected ? 3 : 2.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: selected ? 0.38 : 0.28,
                        ),
                        blurRadius: selected ? 10 : 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.directions_car_filled_rounded,
                    size: selected ? 23 : 20,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }
    return markers;
  }
}
