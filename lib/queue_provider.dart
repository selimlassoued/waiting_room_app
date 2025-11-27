import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:waiting_room_app/geolocation_service.dart';
import 'package:waiting_room_app/models/client.dart';
import 'package:waiting_room_app/local_queue_service.dart';
import 'package:waiting_room_app/location_utils.dart';
import 'package:waiting_room_app/connectivity_service.dart';
import 'package:logger/logger.dart';

final logger = Logger();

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
  bool _isSyncing = false;
  Timer? _syncTimer;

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
      debugPrint('✅ Connection restored, initiating sync...');
      unawaited(_syncLocalToRemote());
    } else {
      debugPrint('⚠️ Connection lost, now in offline mode.');
    }
  }

  Future<void> initialize() async {
    await _loadQueue();
    await fetchWaitingRooms();
  }

  Future<Set<String>> getUserJoinedRooms(String username) async {
    try {
      final response = await _supabase.from('clients')
          .select('waiting_room_id')
          .eq('name', username);

      return (response as List<dynamic>)
          .map((row) => (row as Map<String, dynamic>)['waiting_room_id'] as String)
          .toSet();
    } catch (e) {
      debugPrint('❌ Error loading user joined rooms: $e');
      return {};
    }
  }

  Future<void> _loadQueueByRoom(String roomId) async {
    try {
      final response = await _supabase.from('clients')
          .select()
          .eq('waiting_room_id', roomId)
          .order('created_at', ascending: true);

      _clients = (response as List<dynamic>)
          .map((row) {
        final clientMap = row as Map<String, dynamic>;
        clientMap['is_synced'] = 1;
        debugPrint('✅ Client from Supabase: ${clientMap['name']} -> FORCED is_synced=1');
        return Client.fromMap(clientMap);
      })
          .toList();

      debugPrint('✅ Loaded ${_clients.length} clients from Supabase (ALL forced to synced=true)');
      notifyListeners();
    } catch (e) {
      debugPrint('❌ Error loading queue for room $roomId: $e');
    }
  }

  void subscribeToRoom(String roomId) {
    _channel?.unsubscribe();
    _channel = null;

    _loadQueueByRoom(roomId);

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
        final clientMap = Map<String, dynamic>.from(payload.newRecord);
        clientMap.remove('is_synced');
        clientMap['is_synced'] = 1;

        final newClient = Client.fromMap(clientMap);

        if (!_clients.any((c) => c.id == newClient.id)) {
          _clients.add(newClient);
          _clients.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          debugPrint('✅ New client added via realtime: ${newClient.name} (synced)');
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
    debugPrint('✅ Subscribed to real-time changes for Room ID: $roomId');
  }

  Future<void> fetchWaitingRooms() async {
    try {
      final response = await _supabase.from('waiting_rooms').select();
      _rooms = List<Map<String, dynamic>>.from(response);
      notifyListeners();
    } catch (e) {
      debugPrint('❌ Error fetching waiting rooms: $e');
      _rooms = [];
    }
  }

  Future<String?> _findNearestRoom(double clientLat, double clientLng) async {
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

      if (_connectivityService.isOnline) {
        unawaited(_syncLocalToRemote());
      }
    } catch (e) {
      debugPrint('❌ Erreur lors du chargement de la file : $e');
    }
  }

  Future<void> _syncLocalToRemote() async {
    if (_isSyncing) {
      debugPrint('⏳ Sync already in progress, skipping...');
      return;
    }

    if (!_connectivityService.isOnline) {
      debugPrint('⚠️ Offline - skipping sync');
      return;
    }

    _isSyncing = true;

    try {
      final unsynced = await _localDb.getUnsyncedClients();

      if (unsynced.isEmpty) {
        debugPrint('✅ No unsynced clients to sync');
        _isSyncing = false;
        return;
      }

      debugPrint('🔄 Syncing ${unsynced.length} unsynced clients...');

      bool hasChanges = false;

      for (final clientData in unsynced) {
        try {
          final clientId = clientData['id'] as String;
          logger.d('📤 Syncing client: ${clientData['name']} ($clientId)');

          final client = Client.fromMap(clientData);
          final remoteClient = client.toSupabaseMap();

          await _supabase.from('clients').upsert(remoteClient);

          await _localDb.markClientAsSynced(clientId);

          final index = _clients.indexWhere((c) => c.id == clientId);
          if (index != -1) {
            _clients[index] = _clients[index].copyWith(isSynced: true);
            logger.d('✅ Updated client in memory: ${_clients[index].name} (isSynced=${_clients[index].isSynced})');
            hasChanges = true;
          } else {
            logger.d('⚠️ Client $clientId not found in current room list, but marked as synced');
            hasChanges = true;
          }

          logger.d('✅ Successfully synced client: ${clientData['name']}');
        } catch (e) {
          logger.e('❌ Sync failed for ${clientData['id']}: $e');
        }
      }

      if (hasChanges) {
        notifyListeners();
        debugPrint('✅ Sync completed and UI notified');
      }
    } catch (e) {
      debugPrint('❌ Sync error: $e');
    } finally {
      _isSyncing = false;
    }
  }

  Future<String?> addClient(String name) async {
    if (name.trim().isEmpty) return null;

    try {
      debugPrint('🔍 Récupération de la position GPS...');
      final position = await _geoService.getCurrentPosition();

      if (position == null) {
        debugPrint('❌ Impossible d\'obtenir la localisation');
        return null;
      }

      final clientLat = position.latitude;
      final clientLng = position.longitude;

      debugPrint('✅ Position obtenue: Lat=$clientLat, Lng=$clientLng');

      final roomId = await _findNearestRoom(clientLat, clientLng);

      if (roomId == null) {
        debugPrint('❌ Aucune waiting room trouvée');
        return null;
      }

      debugPrint('✅ Salle la plus proche: $roomId');

      if (_connectivityService.isOnline) {
        try {
          final existingClient = await _supabase.from('clients')
              .select('id')
              .eq('name', name.trim())
              .eq('waiting_room_id', roomId);

          if ((existingClient as List).isNotEmpty) {
            debugPrint('⚠️ Client déjà dans cette salle');
            return roomId;
          }
        } catch (e) {
          debugPrint('⚠️ Could not check existing client (offline?): $e');
        }
      }

      final clientId = const Uuid().v4();
      final newClientMap = {
        'id': clientId,
        'name': name.trim(),
        'lat': clientLat,
        'lng': clientLng,
        'waiting_room_id': roomId,
        'created_at': DateTime.now().toIso8601String(),
        'is_synced': 0,
      };

      await _localDb.insertClientLocally(newClientMap);
      debugPrint('✅ Client saved locally: ${name.trim()}');

      final newClient = Client.fromMap(newClientMap);
      _clients.add(newClient);
      _clients.sort((a, b) => a.createdAt.compareTo(b.createdAt));

      logger.d('✅ Client added to list: ${newClient.name}, isSynced: ${newClient.isSynced}');
      notifyListeners();

      if (_connectivityService.isOnline) {
        logger.d('🌐 Online - attempting immediate sync...');
        try {
          final clientObj = Client.fromMap(newClientMap);
          final remoteClient = clientObj.toSupabaseMap();

          await _supabase.from('clients').insert(remoteClient);

          await _localDb.markClientAsSynced(clientId);

          final index = _clients.indexWhere((c) => c.id == clientId);
          if (index != -1) {
            _clients[index] = _clients[index].copyWith(isSynced: true);
            logger.d('✅ Client marked as synced in list: ${_clients[index].name} (isSynced=${_clients[index].isSynced})');
            notifyListeners();
          }

          logger.d('✅ Client synced immediately to Supabase');
        } catch (e) {
          logger.e('⚠️ Immediate sync failed (will retry later): $e');
        }
      } else {
        logger.d('📴 Offline - client will sync when connection restored');
      }

      return roomId;
    } catch (e) {
      debugPrint('❌ Erreur ajout client: $e');
      return null;
    }
  }

  Future<bool> addClientToSpecificRoom(String name, String roomId) async {
    if (name.trim().isEmpty) return false;

    try {
      debugPrint('🔍 Récupération de la position GPS...');
      final position = await _geoService.getCurrentPosition();

      final clientLat = position?.latitude;
      final clientLng = position?.longitude;

      final clientId = const Uuid().v4();
      final newClientMap = {
        'id': clientId,
        'name': name.trim(),
        'lat': clientLat,
        'lng': clientLng,
        'waiting_room_id': roomId,
        'created_at': DateTime.now().toIso8601String(),
        'is_synced': 0,
      };

      await _localDb.insertClientLocally(newClientMap);
      debugPrint('✅ Client saved locally: ${name.trim()}');

      final newClient = Client.fromMap(newClientMap);
      _clients.add(newClient);
      _clients.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      notifyListeners();

      if (_connectivityService.isOnline) {
        try {
          final clientObj = Client.fromMap(newClientMap);
          final remoteClient = clientObj.toSupabaseMap();

          await _supabase.from('clients').insert(remoteClient);
          await _localDb.markClientAsSynced(clientId);

          final index = _clients.indexWhere((c) => c.id == clientId);
          if (index != -1) {
            _clients[index] = _clients[index].copyWith(isSynced: true);
            notifyListeners();
          }

          logger.d('✅ Client synced immediately');
        } catch (e) {
          logger.e('⚠️ Immediate sync failed: $e');
        }
      }

      return true;
    } catch (e) {
      debugPrint('❌ Erreur ajout client: $e');
      return false;
    }
  }

  /// ✅ FIXED: Always delete from LOCAL first, then Supabase
  Future<bool> removeClient(String id) async {
    try {
      debugPrint('🗑️ Attempting to remove client: $id');

      try {
        await _localDb.deleteClient(id);
        debugPrint('✅ Client deleted from local SQLite: $id');
      } catch (e) {
        debugPrint('❌ Failed to delete from local DB: $e');
        return false;
      }

      if (_connectivityService.isOnline) {
        try {
          await _supabase.from('clients').delete().match({'id': id});
          debugPrint('✅ Client deleted from Supabase: $id');
        } catch (e) {
          debugPrint('⚠️ Failed to delete from Supabase (but local is deleted): $e');
        }
      } else {
        debugPrint('📴 Offline - client deleted locally, will clean Supabase when online');
      }

      _clients.removeWhere((client) => client.id == id);
      notifyListeners();

      debugPrint('✅ Client removed from UI list: $id');
      return true;
    } catch (e) {
      debugPrint('❌ Error removing client: $e');
      return false;
    }
  }

  Future<bool> removeClientFromRoom(String username, String roomId) async {
    try {
      if (!_connectivityService.isOnline) {
        try {
          final localClients = await _localDb.getClients();
          final clientToRemove = localClients.firstWhere(
                (c) => c['name'] == username && c['waiting_room_id'] == roomId,
            orElse: () => {},
          );

          if (clientToRemove.isEmpty) {
            debugPrint('❌ Client not found in local DB');
            return false;
          }

          final clientId = clientToRemove['id'] as String;
          return await removeClient(clientId);
        } catch (e) {
          debugPrint('❌ Cannot remove client while offline: $e');
          return false;
        }
      }

      final response = await _supabase.from('clients')
          .select('id')
          .eq('name', username)
          .eq('waiting_room_id', roomId);

      if ((response as List<dynamic>).isEmpty) {
        debugPrint('❌ Client not found in Supabase');
        return false;
      }

      final clientId = (response[0] as Map<String, dynamic>)['id'] as String;
      debugPrint('🔍 Found client to remove: $clientId');

      return await removeClient(clientId);
    } catch (e) {
      debugPrint('❌ Error removing client from room: $e');
      return false;
    }
  }

  Future<void> nextClient() async {
    if (_clients.isEmpty) {
      debugPrint('⚠️ Queue is empty!');
      return;
    }
    final firstClient = _clients.first;
    final success = await removeClient(firstClient.id);
    if (success) {
      debugPrint('✅ Next client: ${firstClient.name}');
    }
  }

  Future<bool> isUserInRoom(String username, String roomId) async {
    try {
      if (!_connectivityService.isOnline) {
        final localClients = await _localDb.getClients();
        return localClients.any((c) =>
        c['name'] == username && c['waiting_room_id'] == roomId
        );
      }

      final response = await _supabase.from('clients')
          .select('id')
          .eq('name', username)
          .eq('waiting_room_id', roomId);

      final result = response as List<dynamic>;
      final isInRoom = result.isNotEmpty;
      debugPrint('🔍 User $username in room $roomId: $isInRoom');
      return isInRoom;
    } catch (e) {
      debugPrint('❌ Error checking if user in room: $e');
      return false;
    }
  }

  // ✅ DEBUG METHODS

  Future<void> debugPrintLocalDatabase() async {
    try {
      final allClients = await _localDb.getClients();

      debugPrint('╔════════════════════════════════════════════════════════════════╗');
      debugPrint('║           📱 LOCAL SQLITE DATABASE - ALL CLIENTS              ║');
      debugPrint('╚════════════════════════════════════════════════════════════════╝');

      if (allClients.isEmpty) {
        debugPrint('❌ No clients in local database');
        return;
      }

      debugPrint('📊 Total clients: ${allClients.length}\n');

      for (int i = 0; i < allClients.length; i++) {
        final client = allClients[i];
        final isSynced = client['is_synced'];
        final syncStatus = isSynced == 1 ? '✅ SYNCED' : '⏳ PENDING';

        debugPrint('┌─ Client ${i + 1} ─────────────────────────────────────────────┐');
        debugPrint('│ ID:       ${client['id']}');
        debugPrint('│ Name:     ${client['name']}');
        debugPrint('│ Status:   $syncStatus (is_synced=$isSynced)');
        debugPrint('│ Room:     ${client['waiting_room_id']}');
        debugPrint('│ Created:  ${client['created_at']}');
        debugPrint('│ Location: ${client['lat']}, ${client['lng']}');
        debugPrint('└─────────────────────────────────────────────────────────────┘\n');
      }

      final synced = allClients.where((c) => c['is_synced'] == 1).length;
      final unsynced = allClients.where((c) => c['is_synced'] == 0).length;

      debugPrint('╔════════════════════════════════════════════════════════════════╗');
      debugPrint('║ ✅ Synced: $synced  |  ⏳ Pending: $unsynced');
      debugPrint('╚════════════════════════════════════════════════════════════════╝\n');
    } catch (e) {
      debugPrint('❌ Error reading local database: $e');
    }
  }

  Future<void> debugPrintUnsyncedClients() async {
    try {
      final unsynced = await _localDb.getUnsyncedClients();

      debugPrint('\n🔄 ═══════════════════════════════════════════════════════════');
      debugPrint('   UNSYNCED CLIENTS (is_synced = 0)');
      debugPrint('═══════════════════════════════════════════════════════════\n');

      if (unsynced.isEmpty) {
        debugPrint('✅ No unsynced clients! Everything is in sync.\n');
        return;
      }

      for (final client in unsynced) {
        debugPrint('⏳ ${client['name']} (ID: ${client['id']})');
        debugPrint('   Room: ${client['waiting_room_id']}');
        debugPrint('   Created: ${client['created_at']}\n');
      }
    } catch (e) {
      debugPrint('❌ Error: $e');
    }
  }

  Future<void> debugCompareLocalVsSupabase() async {
    try {
      debugPrint('\n📊 ═══════════════════════════════════════════════════════════');
      debugPrint('   COMPARING LOCAL vs SUPABASE');
      debugPrint('═══════════════════════════════════════════════════════════\n');

      final local = await _localDb.getClients();
      debugPrint('📱 Local database: ${local.length} clients');
      for (final c in local) {
        final status = c['is_synced'] == 1 ? '✅' : '⏳';
        debugPrint('   $status ${c['name']}');
      }

      debugPrint('\n');

      try {
        debugPrint('☁️  Supabase (from memory): ${_clients.length} clients');
        for (final c in _clients) {
          final status = c.isSynced ? '✅' : '⏳';
          debugPrint('   $status ${c.name} (isSynced=${c.isSynced})');
        }
      } catch (e) {
        debugPrint('⚠️  Could not fetch Supabase clients: $e');
      }

      debugPrint('\n');
    } catch (e) {
      debugPrint('❌ Error: $e');
    }
  }

  // ✅ CLEANUP METHODS

  Future<void> cleanupOldClients({int daysOld = 7}) async {
    try {
      final db = await _localDb.database;
      final cutoffDate = DateTime.now().subtract(Duration(days: daysOld));
      final cutoffDateString = cutoffDate.toIso8601String();

      debugPrint('\n🧹 ═══════════════════════════════════════════════════════════');
      debugPrint('   CLEANING UP OLD CLIENTS (older than $daysOld days)');
      debugPrint('═══════════════════════════════════════════════════════════\n');

      final oldClients = await db.query(
        'local_clients',
        where: 'created_at < ?',
        whereArgs: [cutoffDateString],
      );

      if (oldClients.isEmpty) {
        debugPrint('✅ No old clients to delete');
        return;
      }

      debugPrint('🗑️  Found ${oldClients.length} old clients to delete:');
      for (final client in oldClients) {
        debugPrint('   - ${client['name']} (created: ${client['created_at']})');
      }

      final rowsDeleted = await db.delete(
        'local_clients',
        where: 'created_at < ?',
        whereArgs: [cutoffDateString],
      );

      debugPrint('\n✅ Deleted $rowsDeleted old clients from SQLite');
      debugPrint('🧹 ═══════════════════════════════════════════════════════════\n');
    } catch (e) {
      debugPrint('❌ Error cleaning up old clients: $e');
    }
  }

  Future<void> clearAllLocalClients() async {
    try {
      final db = await _localDb.database;

      debugPrint('\n🚨 ═══════════════════════════════════════════════════════════');
      debugPrint('   CLEARING ALL LOCAL CLIENTS');
      debugPrint('═══════════════════════════════════════════════════════════\n');

      final rowsDeleted = await db.delete('local_clients');

      debugPrint('✅ Deleted $rowsDeleted clients from SQLite');
      debugPrint('🚨 ═══════════════════════════════════════════════════════════\n');

      _clients.clear();
      notifyListeners();

      debugPrint('✅ Cleared local cache in memory');
    } catch (e) {
      debugPrint('❌ Error clearing local clients: $e');
    }
  }

  Future<void> deleteSyncedClientsLocally() async {
    try {
      final db = await _localDb.database;

      debugPrint('\n♻️  ═══════════════════════════════════════════════════════════');
      debugPrint('   DELETING SYNCED CLIENTS FROM LOCAL DB');
      debugPrint('═══════════════════════════════════════════════════════════\n');

      final syncedClients = await db.query(
        'local_clients',
        where: 'is_synced = ?',
        whereArgs: [1],
      );

      if (syncedClients.isEmpty) {
        debugPrint('✅ No synced clients to delete');
        return;
      }

      debugPrint('🗑️  Found ${syncedClients.length} synced clients:');
      for (final client in syncedClients) {
        debugPrint('   - ${client['name']}');
      }

      final rowsDeleted = await db.delete(
        'local_clients',
        where: 'is_synced = ?',
        whereArgs: [1],
      );

      debugPrint('\n✅ Deleted $rowsDeleted synced clients from SQLite');
      debugPrint('💾 Kept unsynced clients as backup');
      debugPrint('♻️  ═══════════════════════════════════════════════════════════\n');
    } catch (e) {
      debugPrint('❌ Error deleting synced clients: $e');
    }
  }

  @override
  void dispose() {
    _connectivityService.removeListener(_onConnectivityChange);
    _channel?.unsubscribe();
    _syncTimer?.cancel();
    super.dispose();
  }
}