/// Approximate centre points for the live Homs neighborhoods.
///
/// `POST /addresses` requires `lat/lng` and the server finds the
/// neighborhood from the point, but the app has no map picker and
/// `GET /neighborhoods` returns no coordinates. Until either exists the
/// address is sent at its neighborhood's centre (the map row is red
/// «غير مدعوم» in checkout).
// BACKEND: MISSING lat/lng on GET /neighborhoods, or neighborhood_id on
// POST /addresses.
abstract final class NeighborhoodCentroids {
  /// Homs city point (the address form's earlier fixed point).
  static const homs = (lat: 34.7324, lng: 36.7137);

  static const byId = <int, ({double lat, double lng})>{
    1: (lat: 34.7480, lng: 36.6880), // الوعر
    2: (lat: 34.7215, lng: 36.7055), // الإنشاءات
    3: (lat: 34.7300, lng: 36.7050), // الحمراء
    4: (lat: 34.7190, lng: 36.7210), // عكرمة
    5: (lat: 34.7150, lng: 36.7280), // الزهراء
    6: (lat: 34.7380, lng: 36.7100), // الغوطة
    7: (lat: 34.7410, lng: 36.7260), // كرم الشامي
    8: (lat: 34.7300, lng: 36.7180), // باب السباع
  };

  static ({double lat, double lng}) of(int? neighborhoodId) =>
      byId[neighborhoodId] ?? homs;
}
