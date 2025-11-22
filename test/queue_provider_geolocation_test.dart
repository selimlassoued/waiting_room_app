import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mocktail/mocktail.dart';
import 'package:waiting_room_app/geolocation_service.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:waiting_room_app/connectivity_service.dart';

// Mocks
class MockGeolocationService extends Mock implements GeolocationService {}
class MockConnectivityService extends Mock implements ConnectivityService {}

void main() {
  test('addClient saves client with geolocation', () async {
    final mockGeo = MockGeolocationService();
    final mockConnectivity = MockConnectivityService();

    // Configure connectivity mock
    when(() => mockConnectivity.isOnline).thenReturn(true);
    when(() => mockConnectivity.addListener(any())).thenAnswer((_) {});
    when(() => mockConnectivity.removeListener(any())).thenAnswer((_) {});

    final mockPos = Position(
      latitude: 37.7749,
      longitude: -122.4194,
      timestamp: DateTime.now(),
      accuracy: 5.0,
      altitude: 0.0,
      heading: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
      altitudeAccuracy: 0.0,
      headingAccuracy: 0.0,
    );

    when(() => mockGeo.getCurrentPosition()).thenAnswer((_) async => mockPos);

    // ✔️ FIXED: Add connectivityService
    final provider = QueueProvider(
      geoService: mockGeo,
      connectivityService: mockConnectivity,
    );

    await provider.addClient('Test User');

    final client = provider.clients.last;
    expect(client.lat, 37.7749);
    expect(client.lng, -122.4194);
  });
}
