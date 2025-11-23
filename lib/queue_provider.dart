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

    _loadQueueByRoom(roomId);

    // 3. Créer un nouveau canal temps réel filtré par l'ID de la salle
    _channel = _supabase.channel('room_$roomId');

    _channel!.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'clients',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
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

    _channel!.onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: 'clients',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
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
    // Recharger les salles pour être sûr d'avoir les données à jour
    await fetchWaitingRooms();

    if (_rooms.isEmpty) {
      debugPrint('❌ Aucune waiting room disponible');
      return null;
    }

    double minDistance = double.infinity;
    String? nearestRoomId;

    debugPrint('🔍 Recherche de la salle la plus proche pour position: ($clientLat, $clientLng)');
    debugPrint('📍 Nombre de salles disponibles: ${_rooms.length}');

    for (var room in _rooms) {
      final roomLat = (room['latitude'] as double?) ?? 0.0;
      final roomLng = (room['longitude'] as double?) ?? 0.0;
      final roomId = room['id'] as String?;
      final roomName = room['name'] ?? 'Sans nom';

      // ⚠️ Ignorer les salles avec coordonnées invalides (0.0, 0.0)
      if (roomLat == 0.0 && roomLng == 0.0) {
        debugPrint('⚠️ Salle "$roomName" ($roomId) a des coordonnées invalides (0.0, 0.0) - ignorée');
        continue;
      }

      final distance = calculateDistance(clientLat, clientLng, roomLat, roomLng);

      debugPrint('📏 Salle "$roomName" ($roomId) à ($roomLat, $roomLng) - Distance: ${distance.toStringAsFixed(2)} km');

      if (distance < minDistance) {
        minDistance = distance;
        nearestRoomId = roomId;
      }
    }

    if (nearestRoomId != null) {
      debugPrint('✅ Salle la plus proche trouvée: $nearestRoomId à ${minDistance.toStringAsFixed(2)} km');
    } else {
      debugPrint('❌ Aucune salle valide trouvée');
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

  // ✅ CORRECTION: Retourne l'ID de la waiting room assignée
  Future<String?> addClient(String name) async {
    if (name.trim().isEmpty) return null;

    try {
      // Obtenir la position GPS
      debugPrint('🔍 Récupération de la position GPS...');
      final position = await _geoService.getCurrentPosition();

      if (position == null) {
        debugPrint('❌ Impossible d\'obtenir la localisation');
        return null;
      }

      final clientLat = position.latitude;
      final clientLng = position.longitude;

      debugPrint('✅ Position obtenue: Lat=$clientLat, Lng=$clientLng');

      // Trouver la salle la plus proche
      final roomId = await _findNearestRoom(clientLat, clientLng);

      if (roomId == null) {
        debugPrint('❌ Aucune waiting room trouvée');
        return null;
      }

      debugPrint('✅ Salle la plus proche: $roomId');

      // Créer le client avec la salle assignée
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

      // Synchroniser en arrière-plan
      unawaited(_syncLocalToRemote());

      debugPrint('✅ Client ajouté et assigné à la salle: $roomId');

      // ✅ MODIFICATION: Retourner l'ID de la salle pour la navigation
      return roomId;

    } catch (e) {
      debugPrint('❌ Erreur ajout client: $e');
      return null;
    }
  }
  // Supprimer l'ancienne fonction _assignClientToNearestRoom car on n'en a plus besoin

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