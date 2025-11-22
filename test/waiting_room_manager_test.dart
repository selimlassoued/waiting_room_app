import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:waiting_room_app/models/client.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:waiting_room_app/geolocation_service.dart';
import 'package:waiting_room_app/connectivity_service.dart';
import 'package:geolocator/geolocator.dart';

// Mocks
class MockGeoService extends Mock implements GeolocationService {}
class MockConnectivityService extends Mock implements ConnectivityService {}

void main() {
  late MockGeoService mockGeo;
  late MockConnectivityService mockConn;

  setUp(() {
    mockGeo = MockGeoService();
    mockConn = MockConnectivityService();

    // Mock position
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

    // Mock connectivity getter
    when(() => mockConn.isOnline).thenReturn(true);
    when(() => mockConn.addListener(any())).thenAnswer((_) {});
    when(() => mockConn.removeListener(any())).thenAnswer((_) {});
  });

  test('should add a client to the waiting list', () async {
    final manager = QueueProvider(
      geoService: mockGeo,
      connectivityService: mockConn,
    );

    await manager.addClient('John Doe');

    expect(manager.clients.length, 1);
    expect(manager.clients.first.name, 'John Doe');
  });

  test('should remove a client from the waiting list', () async {
    final manager = QueueProvider(
      geoService: mockGeo,
      connectivityService: mockConn,
    );

    await manager.addClient('John Doe');
    await manager.addClient('Jane Doe');

    final firstId = manager.clients.first.id;
    await manager.removeClient(firstId);

    expect(manager.clients.length, 1);
    expect(manager.clients.first.name, 'Jane Doe');
  });

  test('should remove the first client when nextClient() is called', () async {
    final manager = QueueProvider(
      geoService: mockGeo,
      connectivityService: mockConn,
    );

    await manager.addClient('Client A');
    await manager.addClient('Client B');

    await manager.nextClient();

    expect(manager.clients.length, 1);
    expect(manager.clients.first.name, 'Client B');
  });
}
