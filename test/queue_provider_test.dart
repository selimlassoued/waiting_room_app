import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:waiting_room_app/geolocation_service.dart';
import 'package:waiting_room_app/connectivity_service.dart';
import 'package:geolocator/geolocator.dart';

// Mocks
class MockSupabaseClient extends Mock implements SupabaseClient {}
class MockGeolocationService extends Mock implements GeolocationService {}
class MockConnectivityService extends Mock implements ConnectivityService {}

void main() {
  late MockSupabaseClient mockSupabaseClient;
  late MockGeolocationService mockGeo;
  late MockConnectivityService mockConnectivity;

  setUp(() {
    mockSupabaseClient = MockSupabaseClient();
    mockGeo = MockGeolocationService();
    mockConnectivity = MockConnectivityService();

    // Required by QueueProvider
    when(() => mockConnectivity.isOnline).thenReturn(true);
    when(() => mockConnectivity.addListener(any())).thenAnswer((_) {});
    when(() => mockConnectivity.removeListener(any())).thenAnswer((_) {});

    // Fake location
    when(() => mockGeo.getCurrentPosition()).thenAnswer(
          (_) async => Position(
        latitude: 1.0,
        longitude: 2.0,
        timestamp: DateTime.now(),
        accuracy: 5,
        altitude: 0,
        heading: 0,
        speed: 0,
        speedAccuracy: 0,
        altitudeAccuracy: 0,
        headingAccuracy: 0,
      ),
    );
  });

  test('should add a client to the waiting list', () async {
    final manager = QueueProvider(
      geoService: mockGeo,
      connectivityService: mockConnectivity,
    );

    await manager.addClient('John Doe');

    expect(manager.clients.length, 1);
    expect(manager.clients.first.name, 'John Doe');
  });
}
