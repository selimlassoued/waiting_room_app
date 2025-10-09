import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:waiting_room_app/models/client.dart';

class QueueProvider extends ChangeNotifier {
  final List<Client> _clients = [];
  List<Client> get clients => _clients;

  late final SupabaseClient _supabase;
  RealtimeChannel? _channel;
  
  QueueProvider.testing(SupabaseClient client) {
    _supabase = client;
  }

  QueueProvider() {
    _supabase = Supabase.instance.client;
    _fetchInitialClients();
    _setupRealtimeSubscription();
  }

  Future<void> _fetchInitialClients() async {
    try {
      final data = await _supabase.from('clients').select().order('created_at');

      _clients
        ..clear()
        ..addAll(
          data.map<Client>((row) => Client.fromMap(row as Map<String, dynamic>)),
        );
      notifyListeners();
    } catch (e) {
      debugPrint('Error fetching clients: $e');
    }
  }

  void _setupRealtimeSubscription() {
    _channel = _supabase.channel('public:clients');

    _channel!.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'clients',
      callback: (payload) {
        final newClient = Client.fromMap(payload.newRecord as Map<String, dynamic>);
        _clients.add(newClient);
        _clients.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        notifyListeners();
      },
    );

    _channel!.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'clients',
      callback: (payload) {
        final deletedId = payload.oldRecord['id'];
        _clients.removeWhere((client) => client.id == deletedId);
        notifyListeners();
      },
    );

    _channel!.subscribe();
  }

  Future<bool> addClient(String name) async {
    if (name.trim().isEmpty) return false;
    try {
      await _supabase.from('clients').insert({'name': name.trim()});
      return true;
    } catch (e) {
      debugPrint('Failed to add client: $e');
      return false;
    }
  }

  Future<bool> removeClient(String id) async {
    try {
      await _supabase.from('clients').delete().match({'id': id});
      return true;
    } catch (e) {
      debugPrint('Failed to remove client: $e');
      return false;
    }
  }

  Future<void> nextClient() async {
    if (_clients.isEmpty) {
      debugPrint('Queue is empty!');
      return;
    }
    final firstClient = _clients.first;
    final success = await removeClient(firstClient.id);
    if (success) {
      debugPrint('Next client: ${firstClient.name}');
    }
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}
