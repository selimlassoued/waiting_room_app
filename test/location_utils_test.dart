import 'package:flutter_test/flutter_test.dart';
import 'package:waiting_room_app/location_utils.dart';

void main() {
  test('distance non nulle entre deux points proches', () {
    final d = calculateDistance(0.0, 0.0, 0.001, 0.001);
    expect(d, greaterThan(0.0));
  });

  test('distance symétrique', () {
    final d1 = calculateDistance(36.8065, 10.1815, 36.8188, 10.1650);
    final d2 = calculateDistance(36.8188, 10.1650, 36.8065, 10.1815);
    expect((d1 - d2).abs(), lessThan(1e-6));
  });
}