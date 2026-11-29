import 'package:latlong2/latlong.dart' as ll;

class OwnerOnboardingConstants {
  static const List<Map<String, dynamic>> majorCities = [
    {'name': 'Lahore', 'coords': ll.LatLng(31.5204, 74.3587)},
    {'name': 'Karachi', 'coords': ll.LatLng(24.8607, 67.0011)},
    {'name': 'Islamabad', 'coords': ll.LatLng(33.6844, 73.0479)},
    {'name': 'Rawalpindi', 'coords': ll.LatLng(33.5651, 73.0169)},
    {'name': 'Faisalabad', 'coords': ll.LatLng(31.4504, 73.1350)},
    {'name': 'Multan', 'coords': ll.LatLng(30.1575, 71.5249)},
    {'name': 'Peshawar', 'coords': ll.LatLng(34.0151, 71.5249)},
  ];

  static const List<String> pakistaniBanks = [
    'Meezan Bank',
    'Habib Bank Limited (HBL)',
    'Bank Alfalah',
    'MCB Bank',
    'United Bank Limited (UBL)',
    'Allied Bank Limited (ABL)',
    'Faysal Bank',
    'Standard Chartered Pakistan',
  ];

  /// Returns the closest city name in [majorCities] to [point] (used when
  /// "Use Current GPS" is tapped on the Shop Location step).
  static String nearestCity(ll.LatLng point) {
    const distance = ll.Distance();
    String bestName = majorCities.first['name'] as String;
    double bestKm = double.infinity;
    for (final c in majorCities) {
      final km = distance.as(
        ll.LengthUnit.Kilometer,
        point,
        c['coords'] as ll.LatLng,
      );
      if (km < bestKm) {
        bestKm = km;
        bestName = c['name'] as String;
      }
    }
    return bestName;
  }
}

