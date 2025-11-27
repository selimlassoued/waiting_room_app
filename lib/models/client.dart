class Client {
  final String id;
  final String name;
  final DateTime createdAt;
  final double? lat;
  final double? lng;
  final String? waitingRoomId;
  final bool isSynced;

  Client({
    required this.id,
    required this.name,
    required this.createdAt,
    this.lat,
    this.lng,
    this.waitingRoomId,
    this.isSynced = false,
  });

  factory Client.fromMap(Map<String, dynamic> map) {
    // ✅ FIXED: Properly handle is_synced from both SQLite and Supabase
    bool synced = true; // Default to true (data from Supabase is always synced)

    if (map.containsKey('is_synced')) {
      // Only check is_synced if it exists (data from SQLite)
      final syncedValue = map['is_synced'];
      // Handle both integer (SQLite) and boolean (Dart) types
      if (syncedValue is int) {
        synced = syncedValue == 1;
      } else if (syncedValue is bool) {
        synced = syncedValue;
      }
    }
    // If is_synced is NOT in the map (data from Supabase), it stays true

    return Client(
      id: map['id'] as String,
      name: map['name'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      lat: (map['lat'] as num?)?.toDouble(),
      lng: (map['lng'] as num?)?.toDouble(),
      waitingRoomId: map['waiting_room_id'] as String?,
      isSynced: synced,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'created_at': createdAt.toIso8601String(),
      'lat': lat,
      'lng': lng,
      'waiting_room_id': waitingRoomId,
      'is_synced': isSynced ? 1 : 0,
    };
  }

  /// ✅ NEW: Convert to map for Supabase (without is_synced field)
  Map<String, dynamic> toSupabaseMap() {
    return {
      'id': id,
      'name': name,
      'created_at': createdAt.toIso8601String(),
      'lat': lat,
      'lng': lng,
      'waiting_room_id': waitingRoomId,
    };
  }

  Client copyWith({
    String? id,
    String? name,
    DateTime? createdAt,
    double? lat,
    double? lng,
    String? waitingRoomId,
    bool? isSynced,
  }) {
    return Client(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      waitingRoomId: waitingRoomId ?? this.waitingRoomId,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  @override
  String toString() =>
      'Client(id: $id, name: $name, created_at: $createdAt, lat: $lat, lng: $lng, waiting_room_id: $waitingRoomId, is_synced: $isSynced)';
}