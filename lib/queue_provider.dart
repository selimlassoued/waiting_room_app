// lib/queue_provider.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:waiting_room_app/geolocation_service.dart';
import 'package:waiting_room_app/models/client.dart';
import 'package:waiting_room_app/local_queue_service.dart';
import 'package:waiting_room_app/location_utils.dart';
import 'package:waiting_room_app/connectivity_service.dart';

class QueueProvider extends ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;
  final LocalQueueService _localDb = LocalQueueService();
  final GeolocationService _geoService;
  final ConnectivityService _connectivityService;

  List<Client> _clients = [];
  List<Client> get clients => _clients;

  List<Map<String, dynamic>> _rooms = [];
  List<Map<String, dynamic>> get rooms => _rooms;

  RealtimeChannel? _channel;

  QueueProvider({
    GeolocationService? geoService,
    required ConnectivityService connectivityService,
  })  : _geoService = geoService ?? GeolocationService(),
        _connectivityService = connectivityService {
    initialize();
    _connectivityService.addListener(_onConnectivityChange);
  }

  void _onConnectivityChange() {
    if (_connectivityService.isOnline) {
      debugPrint('Connection restored, initiating sync...');
      unawaited(_syncLocalToRemote());
    } else {
      debugPrint('Connection lost, now in offline mode.');
    }
  }

  Future<void> initialize() async {
    await _loadQueue(); 
    await fetchWaitingRooms(); 
  }

  // PARTIE 3.2: Charge les clients du Supabase filtrés par salle
  Future<void> _loadQueueByRoom(String roomId) async {
    try {
      final response = await _supabase.from('clients')
          .select()
          .eq('waiting_room_id', roomId) // Filtrage clé
          .order('created_at', ascending: true);
          
      _clients = (response as List<dynamic>)
          .map((row) => Client.fromMap(row as Map<String, dynamic>))
          .toList();
          
      notifyListeners();
      
    } catch (e) {
      debugPrint('Error loading queue for room $roomId: $e');
    }
  }

  // CORRIGÉ (Partie 3.2): Gère l'abonnement temps réel par salle
  void subscribeToRoom(String roomId) {
    // 1. Annuler l'ancien abonnement
    _channel?.unsubscribe();
    _channel = null;

    // 2. Recharger la file d'attente pour cette nouvelle salle
    _loadQueueByRoom(roomId);

    // 3. Créer un nouveau canal temps réel filtré par l'ID de la salle
    // Le nom du canal est unique à la salle.
    _channel = _supabase.channel('room_$roomId'); 

    // Les filtres ne sont plus créés séparément, mais la logique de filtrage
    // est incorporée dans chaque écouteur pour simplifier et corriger l'erreur d'API.
    
    // 4. Gérer l'insertion (filtrée)
    _channel!.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'clients',
      // Utilisation du filtre intégré (PostgresChangeFilter) avec le type et la valeur
      filter: PostgresChangeFilter( 
        type: PostgresChangeFilterType.eq, // L'opérateur "eq" est impliqué par ce type
        column: 'waiting_room_id', 
        value: roomId,
      ),
      callback: (payload) {
        final newClient = Client.fromMap(payload.newRecord);
        if (!_clients.any((c) => c.id == newClient.id)) {
          _clients.add(newClient);
          _clients.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          notifyListeners();
        }
      },
    );

    // 5. Gérer la suppression (filtrée)
    _channel!.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'clients',
       filter: PostgresChangeFilter( 
        type: PostgresChangeFilterType.eq, // L'opérateur "eq" est impliqué par ce type
        column: 'waiting_room_id', 
        value: roomId,
      ),
      callback: (payload) {
        final deletedId = payload.oldRecord['id'];
        _clients.removeWhere((client) => client.id == deletedId);
        notifyListeners();
      },
    );

    _channel!.subscribe();
    debugPrint('Subscribed to real-time changes for Room ID: $roomId');
  }

  Future<void> fetchWaitingRooms() async {
    try {
      final response = await _supabase.from('waiting_rooms').select();
      _rooms = List<Map<String, dynamic>>.from(response);
      notifyListeners();
    } catch (e) {
      debugPrint('Error fetching waiting rooms: $e');
      _rooms = [];
    }
  }

  Future<String?> _findNearestRoom(double clientLat, double clientLng) async {
    if (_rooms.isEmpty) await fetchWaitingRooms();

    double minDistance = double.infinity;
    String? nearestRoomId;

    for (var room in _rooms) {
      final roomLat = (room['latitude'] as double?) ?? 0.0;
      final roomLng = (room['longitude'] as double?) ?? 0.0;

      final distance = calculateDistance(clientLat, clientLng, roomLat, roomLng);

      if (distance < minDistance) {
        minDistance = distance;
        nearestRoomId = room['id'] as String?;
      }
    }
    return nearestRoomId;
  }

  Future<void> _loadQueue() async {
    try {
      final localData = await _localDb.getClients();
      _clients = localData.map((row) => Client.fromMap(row)).toList();
      notifyListeners();

      await _syncLocalToRemote();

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
      final clientLat = position?.latitude ?? 0.0;
      final clientLng = position?.longitude ?? 0.0;

      final roomId = await _findNearestRoom(clientLat, clientLng);

      if (roomId == null) {
        debugPrint('No waiting rooms available or found.');
        return false;
      }

      final newClientMap = {
        'id': const Uuid().v4(),
        'name': name.trim(),
        'lat': clientLat, 
        'lng': clientLng, 
        'waiting_room_id': roomId, 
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
    _connectivityService.removeListener(_onConnectivityChange);
    _channel?.unsubscribe(); 
    super.dispose();
  }
}