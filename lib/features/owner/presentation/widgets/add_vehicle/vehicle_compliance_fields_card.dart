import 'package:flutter/material.dart';

import '../../../../fleet/domain/entities/vehicle_entity.dart';

/// Holds the 5 optional vehicle compliance/asset controllers so
/// [OwnerEditVehicleView] stays strictly under the 250-line cap.
class VehicleComplianceControllers {
  VehicleComplianceControllers(VehicleEntity vehicle)
      : tracker = TextEditingController(text: vehicle.trackerProvider ?? ''),
        insurance = TextEditingController(text: vehicle.insurancePolicy ?? ''),
        chassis = TextEditingController(text: vehicle.chassisNumber ?? ''),
        engine = TextEditingController(text: vehicle.engineNumber ?? ''),
        mileage = TextEditingController(
          text: vehicle.mileageKm != null ? '${vehicle.mileageKm}' : '',
        );

  final TextEditingController tracker;
  final TextEditingController insurance;
  final TextEditingController chassis;
  final TextEditingController engine;
  final TextEditingController mileage;

  String snapshot() =>
      [tracker.text, insurance.text, chassis.text, engine.text, mileage.text]
          .join('|');

  int? get parsedMileage => int.tryParse(mileage.text.trim());

  void dispose() {
    tracker.dispose();
    insurance.dispose();
    chassis.dispose();
    engine.dispose();
    mileage.dispose();
  }
}

/// Editable compliance & technical details card (Tracker, Insurance Policy,
/// Chassis No., Engine No., Current Mileage) matching the Admin Panel car view.
class VehicleComplianceFieldsCard extends StatelessWidget {
  const VehicleComplianceFieldsCard({
    super.key,
    required this.controllers,
    this.onChanged,
  });

  final VehicleComplianceControllers controllers;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 18, color: cs.primary),
              const SizedBox(width: 8),
              Text(
                'Tracker, Insurance & Technical Details',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _field(
            context,
            controller: controllers.tracker,
            label: 'GPS Tracker Provider',
            hint: 'e.g. TPL Trakker, Falcon-i',
            icon: Icons.gps_fixed_rounded,
          ),
          const SizedBox(height: 10),
          _field(
            context,
            controller: controllers.insurance,
            label: 'Insurance Policy',
            hint: 'e.g. EFU Comprehensive #12345',
            icon: Icons.verified_outlined,
          ),
          const SizedBox(height: 10),
          _field(
            context,
            controller: controllers.chassis,
            label: 'Chassis Number',
            hint: 'e.g. NZE141-6012345',
            icon: Icons.confirmation_number_outlined,
          ),
          const SizedBox(height: 10),
          _field(
            context,
            controller: controllers.engine,
            label: 'Engine Number',
            hint: 'e.g. 1NZ-C123456',
            icon: Icons.engineering_outlined,
          ),
          const SizedBox(height: 10),
          _field(
            context,
            controller: controllers.mileage,
            label: 'Current Mileage (km)',
            hint: 'e.g. 48500',
            icon: Icons.speed_rounded,
            keyboardType: TextInputType.number,
          ),
        ],
      ),
    );
  }

  Widget _field(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: (_) => onChanged?.call(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, size: 18),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      ),
    );
  }
}
