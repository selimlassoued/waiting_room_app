import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:waiting_room_app/auth_service.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:geolocator/geolocator.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final SupabaseClient _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _allClients = [];
  bool _isLoading = true;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      await context.read<QueueProvider>().fetchWaitingRooms();

      final usersData = await _supabase
          .from('profiles')
          .select()
          .order('username');
      _users = List<Map<String, dynamic>>.from(usersData);

      final clientsData = await _supabase
          .from('clients')
          .select('*, waiting_rooms(name)')
          .order('created_at', ascending: false);
      _allClients = List<Map<String, dynamic>>.from(clientsData);

      setState(() => _isLoading = false);
    } catch (e) {
      debugPrint('Error loading admin data: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _updateUserRole(String userId, String newRole) async {
    try {
      await _supabase
          .from('profiles')
          .update({'role': newRole})
          .eq('id', userId);

      await _loadData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Role updated to $newRole')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _assignAgentToRoom(String userId, String? roomId) async {
    try {
      await _supabase
          .from('profiles')
          .update({'waiting_room_id': roomId})
          .eq('id', userId);

      await _loadData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Room assignment updated')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _showAddRoomDialog() async {
    final nameController = TextEditingController();
    final latController = TextEditingController();
    final lngController = TextEditingController();
    bool useCurrentLocation = false;
    bool isLoadingLocation = false;

    await showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add New Waiting Room'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Room Name *',
                    hintText: 'e.g., Main Office, Branch A',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                CheckboxListTile(
                  value: useCurrentLocation,
                  onChanged: isLoadingLocation
                      ? null
                      : (value) async {
                    setDialogState(() {
                      useCurrentLocation = value ?? false;
                    });

                    if (value == true) {
                      setDialogState(() => isLoadingLocation = true);
                      try {
                        final position = await _getCurrentLocation();
                        if (position != null) {
                          latController.text = position.latitude.toStringAsFixed(6);
                          lngController.text = position.longitude.toStringAsFixed(6);
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Error getting location: $e'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                        setDialogState(() => useCurrentLocation = false);
                      } finally {
                        setDialogState(() => isLoadingLocation = false);
                      }
                    } else {
                      latController.clear();
                      lngController.clear();
                    }
                  },
                  title: const Text('Use Current Location'),
                  subtitle: isLoadingLocation
                      ? const Row(
                    children: [
                      SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 8),
                      Text('Getting location...'),
                    ],
                  )
                      : null,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: latController,
                  decoration: const InputDecoration(
                    labelText: 'Latitude *',
                    hintText: 'e.g., 36.8065',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  enabled: !useCurrentLocation,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: lngController,
                  decoration: const InputDecoration(
                    labelText: 'Longitude *',
                    hintText: 'e.g., 10.1815',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  enabled: !useCurrentLocation,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isLoadingLocation
                  ? null
                  : () async {
                final name = nameController.text.trim();
                final latStr = latController.text.trim();
                final lngStr = lngController.text.trim();

                if (name.isEmpty || latStr.isEmpty || lngStr.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please fill all fields'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  return;
                }

                final lat = double.tryParse(latStr);
                final lng = double.tryParse(lngStr);

                if (lat == null || lng == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Invalid latitude or longitude'),
                      backgroundColor: Colors.red,
                    ),
                  );
                  return;
                }

                Navigator.pop(context);
                await _createWaitingRoom(name, lat, lng);
              },
              child: const Text('Create Room'),
            ),
          ],
        ),
      ),
    );
  }

  Future<Position?> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services are disabled');
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Location permission denied');
        }
      }

      if (permission == LocationPermission.deniedForever) {
        throw Exception('Location permissions are permanently denied');
      }

      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
    } catch (e) {
      debugPrint('Error getting location: $e');
      rethrow;
    }
  }

  Future<void> _createWaitingRoom(String name, double lat, double lng) async {
    try {
      await _supabase.from('waiting_rooms').insert({
        'name': name,
        'latitude': lat,
        'longitude': lng,
      });

      await _loadData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Room "$name" created successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error creating room: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteWaitingRoom(String roomId, String roomName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Waiting Room'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to delete "$roomName"?'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange.shade200),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning, color: Colors.orange, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This will also remove all clients in this room and unassign agents.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _supabase
          .from('waiting_rooms')
          .delete()
          .eq('id', roomId);

      await _loadData();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Room "$roomName" deleted successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Error deleting room: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();
    final queueProvider = context.watch<QueueProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Chip(
              label: const Text('Admin'),
              avatar: const Icon(Icons.admin_panel_settings, size: 16),
              backgroundColor: Colors.red.shade100,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => authService.signOut(),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.purple.shade50,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatCard(
                  'Rooms',
                  '${queueProvider.rooms.length}',
                  Icons.meeting_room,
                  Colors.blue,
                ),
                _buildStatCard(
                  'Users',
                  '${_users.length}',
                  Icons.people,
                  Colors.green,
                ),
                _buildStatCard(
                  'Clients',
                  '${_allClients.length}',
                  Icons.person,
                  Colors.orange,
                ),
              ],
            ),
          ),

          Container(
            color: Colors.grey.shade200,
            child: Row(
              children: [
                _buildTabButton('Rooms', 0, Icons.meeting_room),
                _buildTabButton('Users', 1, Icons.people),
                _buildTabButton('Clients', 2, Icons.person),
              ],
            ),
          ),

          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: [
                _buildRoomsTab(queueProvider),
                _buildUsersTab(),
                _buildClientsTab(),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (_selectedIndex == 0)
            FloatingActionButton.extended(
              onPressed: _showAddRoomDialog,
              icon: const Icon(Icons.add),
              label: const Text('Add Room'),
              heroTag: 'add_room',
            ),
          const SizedBox(height: 12),
          FloatingActionButton(
            onPressed: _loadData,
            heroTag: 'refresh',
            child: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton(String label, int index, IconData icon) {
    final isSelected = _selectedIndex == index;

    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedIndex = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            border: Border(
              bottom: BorderSide(
                color: isSelected ? Colors.blue : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: isSelected ? Colors.blue : Colors.grey),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? Colors.blue : Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoomsTab(QueueProvider queueProvider) {
    if (queueProvider.rooms.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.meeting_room_outlined, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'No rooms available',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
            SizedBox(height: 8),
            Text(
              'Tap the "+" button to create a room',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: queueProvider.rooms.length,
      itemBuilder: (context, index) {
        final room = queueProvider.rooms[index];
        final roomId = room['id'] as String;
        final roomName = room['name'] ?? 'Unknown';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.blue.shade100,
              child: const Icon(Icons.meeting_room, color: Colors.blue),
            ),
            title: Text(
              roomName,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              '📍 ${room['latitude']?.toStringAsFixed(4)}, '
                  '${room['longitude']?.toStringAsFixed(4)}',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  onPressed: () => _deleteWaitingRoom(roomId, roomName),
                  tooltip: 'Delete room',
                ),
                const Icon(Icons.arrow_forward_ios, size: 16),
              ],
            ),
            onTap: () {
            },
          ),
        );
      },
    );
  }

  Widget _buildUsersTab() {
    if (_users.isEmpty) {
      return const Center(child: Text('No users found'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _users.length,
      itemBuilder: (context, index) {
        final user = _users[index];
        final role = user['role'] ?? 'client';
        final roomId = user['waiting_room_id'];

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ExpansionTile(
            leading: CircleAvatar(
              backgroundColor: _getRoleColor(role),
              child: Text(
                user['username']?[0]?.toUpperCase() ?? '?',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            title: Text(user['username'] ?? 'Unknown'),
            subtitle: Text('Role: $role'),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Change Role:',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Client'),
                          selected: role == 'client',
                          onSelected: (_) => _updateUserRole(user['id'], 'client'),
                        ),
                        ChoiceChip(
                          label: const Text('Agent'),
                          selected: role == 'agent',
                          onSelected: (_) => _updateUserRole(user['id'], 'agent'),
                        ),
                        ChoiceChip(
                          label: const Text('Admin'),
                          selected: role == 'admin',
                          onSelected: (_) => _updateUserRole(user['id'], 'admin'),
                        ),
                      ],
                    ),
                    if (role == 'agent') ...[
                      const SizedBox(height: 16),
                      const Text(
                        'Assign Room:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        value: roomId,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        hint: const Text('Select a room'),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('No room'),
                          ),
                          ...context.read<QueueProvider>().rooms.map((room) {
                            return DropdownMenuItem(
                              value: room['id'],
                              child: Text(room['name'] ?? 'Unknown'),
                            );
                          }),
                        ],
                        onChanged: (newRoomId) {
                          _assignAgentToRoom(user['id'], newRoomId);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildClientsTab() {
    if (_allClients.isEmpty) {
      return const Center(child: Text('No clients in any queue'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _allClients.length,
      itemBuilder: (context, index) {
        final client = _allClients[index];
        final roomName = client['waiting_rooms']?['name'] ?? 'Unknown Room';

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: CircleAvatar(
              child: Text('${index + 1}'),
            ),
            title: Text(client['name'] ?? 'Unknown'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Room: $roomName'),
                Text(
                  'Added: ${_formatDate(client['created_at'])}',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Remove Client'),
                    content: Text('Remove ${client['name']} from queue?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(context, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                        ),
                        child: const Text('Remove'),
                      ),
                    ],
                  ),
                );

                if (confirm == true) {
                  await context.read<QueueProvider>().removeClient(client['id']);
                  await _loadData();
                }
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, size: 28, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(label, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case 'admin':
        return Colors.red;
      case 'agent':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return 'Unknown';
    try {
      final date = DateTime.parse(dateStr);
      final now = DateTime.now();
      final diff = now.difference(date);

      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      return '${diff.inDays}d ago';
    } catch (e) {
      return 'Unknown';
    }
  }
}