import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:waiting_room_app/geolocation_service.dart';
import 'package:waiting_room_app/models/client.dart';
import 'package:waiting_room_app/local_queue_service.dart';

class QueueProvider extends ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;
  final LocalQueueService _localDb = LocalQueueService();
  final GeolocationService _geoService;

  List<Client> _clients = [];
  List<Client> get clients => _clients;

  RealtimeChannel? _channel;

  QueueProvider({GeolocationService? geoService})
      : _geoService = geoService ?? GeolocationService() {
    initialize();
  }

  Future<void> initialize() async {
    await _loadQueue();
  }

  Future<void> _loadQueue() async {
    try {
      final localData = await _localDb.getClients();
      _clients = localData.map((row) => Client.fromMap(row)).toList();
      notifyListeners();

      await _syncLocalToRemote();

      _setupRealtimeSubscription();
    } catch (e) {
      debugPrint('Erreur lors du chargement de la file : $e');
    }
  }

  Future<void> _syncLocalToRemote() async {
    try {
      final unsynced = await _localDb.getUnsyncedClients();
      for (final client in unsynced) {
        try {
          final remoteClient = Map<String, dynamic>.from(client)
            ..remove('is_synced');

          await _supabase.from('clients').upsert(remoteClient);
          await _localDb.markClientAsSynced(client['id'] as String);
        } catch (e) {
          debugPrint('Sync failed for ${client['id']}: $e');
        }
      }

      final refreshed = await _localDb.getClients();
      _clients = refreshed.map((row) => Client.fromMap(row)).toList();
      notifyListeners();
    } catch (e) {
      debugPrint('Erreur de synchronisation locale : $e');
    }
  }

  Future<bool> addClient(String name) async {
    if (name.trim().isEmpty) return false;

    try {
      final position = await _geoService.getCurrentPosition();
      final newClientMap = {
        'id': const Uuid().v4(),
        'name': name.trim(),
        'lat': position?.latitude,
        'lng': position?.longitude,
        'created_at': DateTime.now().toIso8601String(),
        'is_synced': 0,
      };

      await _localDb.insertClientLocally(newClientMap);

      final newClient = Client.fromMap(newClientMap);
      _clients.add(newClient);
      _clients.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      notifyListeners();

      unawaited(_syncLocalToRemote());
      return true;
    } catch (e) {
      debugPrint('Erreur ajout client localement: $e');
      return false;
    }
  }

  void _setupRealtimeSubscription() {
    _channel = _supabase.channel('public:clients');

    _channel!.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'clients',
      callback: (payload) {
        final newClient =
            Client.fromMap(payload.newRecord);
        if (!_clients.any((c) => c.id == newClient.id)) {
          _clients.add(newClient);
          _clients.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          notifyListeners();
        }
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

  Future<bool> removeClient(String id) async {
    try {
      await _supabase.from('clients').delete().match({'id': id});
      await _localDb.deleteClient(id);
      _clients.removeWhere((client) => client.id == id);
      notifyListeners();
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
