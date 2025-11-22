import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waiting_room_app/main.dart';
import 'package:provider/provider.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:waiting_room_app/geolocation_service.dart';
import 'package:waiting_room_app/connectivity_service.dart';
import 'package:mocktail/mocktail.dart';

// Mocks
class MockGeoService extends Mock implements GeolocationService {}
class MockConnectivityService extends Mock implements ConnectivityService {}

void main() {
  late MockGeoService mockGeo;
  late MockConnectivityService mockConn;

  setUp(() {
    mockGeo = MockGeoService();
    mockConn = MockConnectivityService();

    // Mock connectivity
    when(() => mockConn.isOnline).thenReturn(true);
    when(() => mockConn.addListener(any())).thenAnswer((_) {});
    when(() => mockConn.removeListener(any())).thenAnswer((_) {});

    // Mock geo
    when(() => mockGeo.getCurrentPosition()).thenAnswer((_) async => null);
  });

  testWidgets('should add a new client to the list on button tap',
          (WidgetTester tester) async {
        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => QueueProvider(
              geoService: mockGeo,
              connectivityService: mockConn,
            ),
            child: const WaitingRoomApp(),
          ),
        );

        await tester.enterText(find.byType(TextField), 'Alice');
        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();

        expect(find.text('Alice'), findsOneWidget);
        expect(find.text('Clients in Queue: 1'), findsOneWidget);
      });

  testWidgets('should remove a client when delete button is tapped',
          (WidgetTester tester) async {
        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => QueueProvider(
              geoService: mockGeo,
              connectivityService: mockConn,
            ),
            child: const WaitingRoomApp(),
          ),
        );

        await tester.enterText(find.byType(TextField), 'Bob');
        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();

        await tester.tap(find.byIcon(Icons.delete));
        await tester.pump();

        expect(find.text('Bob'), findsNothing);
        expect(find.text('Clients in Queue: 0'), findsOneWidget);
      });

  testWidgets(
      'should remove the first client from the list when "Next Client" is tapped',
          (WidgetTester tester) async {
        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => QueueProvider(
              geoService: mockGeo,
              connectivityService: mockConn,
            ),
            child: const WaitingRoomApp(),
          ),
        );

        await tester.enterText(find.byType(TextField), 'Client A');
        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();

        await tester.enterText(find.byType(TextField), 'Client B');
        await tester.tap(find.byType(ElevatedButton));
        await tester.pump();

        await tester.tap(find.byKey(const Key('nextClientButton')));
        await tester.pump();

        expect(find.text('Client A'), findsNothing);
        expect(find.text('Client B'), findsOneWidget);
        expect(find.text('Clients in Queue: 1'), findsOneWidget);
      });
}
