import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mocktail/mocktail.dart';
import 'package:waiting_room_app/geolocation_service.dart';
import 'package:waiting_room_app/queue_provider.dart';

class MockGeolocationService extends Mock implements GeolocationService {}

void main() {
  test('addClient saves client with geolocation', () async {
    final mockGeo = MockGeolocationService();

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

    final provider = QueueProvider(geoService: mockGeo);
    await provider.addClient('Test User');

    final client = provider.clients.last;
    expect(client.lat, 37.7749);
    expect(client.lng, -122.4194);
  });
}
