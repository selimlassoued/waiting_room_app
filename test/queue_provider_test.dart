import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:waiting_room_app/queue_provider.dart';

// Mock Supabase client
class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockSupabase extends Mock implements Supabase {
  static SupabaseClient? _mockClient;
  
  static void initialize({SupabaseClient? client}) {
    _mockClient = client;
  }
  
  @override
  static SupabaseClient get instance {
    if (_mockClient == null) {
      throw Exception('Mock Supabase not initialized');
    }
    return _mockClient!;
  }
}

void main() {
  late MockSupabaseClient mockSupabaseClient;

  setUp(() {
    mockSupabaseClient = MockSupabaseClient();
    MockSupabase.initialize(client: mockSupabaseClient);
  });

  test('should add a client to the waiting list', () {
    final manager = QueueProvider();
    manager.addClient('John Doe');

    expect(manager.clients.length, 1);
    expect(manager.clients.first, 'John Doe');
  });

  // ... rest of your tests
}