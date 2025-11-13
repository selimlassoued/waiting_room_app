class Client {
  final String id;
  final String name;
  final DateTime createdAt;
  final double? lat; 
  final double? lng;
  Client({required this.id, required this.name, required this.createdAt,this.lat,this.lng,});
  factory Client.fromMap(Map<String, dynamic> map) {
    return Client(
      id: map['id'],
      name: map['name'],
      createdAt: DateTime.parse(map['created_at'] as String),
      lat: (map['lat'] as num?)?.toDouble(),
      lng: (map['lng'] as num?)?.toDouble(),
    );
  }
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'created_at': createdAt.toIso8601String(),
      'lat': lat,
      'lng': lng,
    };
  }

   @override
  String toString() =>
      'Client(id: $id, name: $name, created_at: $createdAt, lat: $lat, lng: $lng)';
}