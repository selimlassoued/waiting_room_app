import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:waiting_room_app/connectivity_service.dart';
import 'package:waiting_room_app/auth_service.dart';

class RoomListScreen extends StatefulWidget {
  const RoomListScreen({super.key});

  @override
  State<RoomListScreen> createState() => _RoomListScreenState();
}

class _RoomListScreenState extends State<RoomListScreen> {
  late Set<String> _userJoinedRooms;

  @override
  void initState() {
    super.initState();
    _userJoinedRooms = {};
    _loadUserJoinedRooms();
  }

  Future<void> _loadUserJoinedRooms() async {
    final authService = context.read<AuthService>();
    final username = authService.userProfile?.username;

    if (username != null) {
      final joinedRooms = await context.read<QueueProvider>().getUserJoinedRooms(username);
      setState(() {
        _userJoinedRooms = joinedRooms;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final queueProvider = context.watch<QueueProvider>();
    final authService = context.watch<AuthService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select a Waiting Room'),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Chip(
              label: Text(authService.userProfile?.role ?? 'client'),
              avatar: const Icon(Icons.person, size: 16),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await authService.signOut();
            },
          ),
        ],
      ),
      body: queueProvider.rooms.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
        itemCount: queueProvider.rooms.length,
        itemBuilder: (context, index) {
          final room = queueProvider.rooms[index];
          final roomId = room['id'] as String? ?? '';
          final roomName = room['name'] as String? ?? 'Unknown Room';
          final roomLat = room['latitude'] as double? ?? 0.0;
          final roomLng = room['longitude'] as double? ?? 0.0;

          if (roomId.isEmpty) return const SizedBox.shrink();

          final isUserInRoom = _userJoinedRooms.contains(roomId);

          return Card(
            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            elevation: 2,
            color: isUserInRoom ? Colors.green.shade50 : null,
            child: ListTile(
              leading: Icon(
                Icons.meeting_room,
                color: isUserInRoom ? Colors.green : Colors.blue,
              ),
              title: Row(
                children: [
                  Text(
                    roomName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (isUserInRoom) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Inscrit',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                'Location: ${roomLat.toStringAsFixed(4)}, ${roomLng.toStringAsFixed(4)}',
              ),
              trailing: Icon(
                isUserInRoom ? Icons.check_circle : Icons.arrow_forward_ios,
                color: isUserInRoom ? Colors.green : Colors.grey,
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => WaitingRoomScreen(
                      roomId: roomId,
                      roomName: roomName,
                    ),
                  ),
                ).then((_) {
                  _loadUserJoinedRooms();
                });
              },
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: queueProvider.fetchWaitingRooms,
        child: const Icon(Icons.refresh),
      ),
    );
  }
}

class WaitingRoomScreen extends StatefulWidget {
  final String roomId;
  final String roomName;
  final bool? userAlreadyJoined;

  const WaitingRoomScreen({
    super.key,
    required this.roomId,
    required this.roomName,
    this.userAlreadyJoined,
  });

  @override
  State<WaitingRoomScreen> createState() => _WaitingRoomScreenState();
}

class _WaitingRoomScreenState extends State<WaitingRoomScreen> {
  bool _isLoading = false;
  bool _isUserInRoom = false;

  @override
  void initState() {
    super.initState();
    _isUserInRoom = widget.userAlreadyJoined ?? false;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<QueueProvider>().subscribeToRoom(widget.roomId);
      _checkIfUserInRoom();
    });
  }

  Future<void> _checkIfUserInRoom() async {
    final authService = context.read<AuthService>();
    final username = authService.userProfile?.username;

    if (username != null) {
      final isInRoom = await context.read<QueueProvider>().isUserInRoom(username, widget.roomId);
      if (mounted) {
        setState(() {
          _isUserInRoom = isInRoom;
          debugPrint('✅ User in room ${widget.roomId}: $_isUserInRoom');
        });
      }
    }
  }

  Future<void> _toggleClientInRoom() async {
    final authService = context.read<AuthService>();
    final queueProvider = context.read<QueueProvider>();
    final username = authService.userProfile?.username;

    if (username == null) return;

    setState(() {
      _isLoading = true;
    });

    try {
      if (_isUserInRoom) {
        final success = await queueProvider.removeClientFromRoom(username, widget.roomId);
        if (success && mounted) {
          setState(() {
            _isUserInRoom = false;
            _isLoading = false;
          });

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Vous avez quitté la file d\'attente'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
        }
      } else {
        final success = await queueProvider.addClientToSpecificRoom(username, widget.roomId);
        if (success && mounted) {
          setState(() {
            _isUserInRoom = true;
            _isLoading = false;
          });

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('✅ Vous avez rejoint la file d\'attente'),
              backgroundColor: Colors.green,
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final connectivityService = context.watch<ConnectivityService>();
    final authService = context.watch<AuthService>();

    final isClient = authService.userProfile?.isClient ?? true;
    final username = authService.userProfile?.username ?? 'Unknown';

    return Scaffold(
      appBar: AppBar(
        title: Text('Queue: ${widget.roomName}'),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Chip(
              label: Text(authService.userProfile?.role ?? 'client'),
              avatar: const Icon(Icons.person, size: 16),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // ✅ Offline mode banner
          if (!connectivityService.isOnline)
            Container(
              padding: const EdgeInsets.all(8),
              color: Colors.red[800],
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.cloud_off, color: Colors.white, size: 16),
                  SizedBox(width: 8),
                  Text(
                    'Offline Mode - Data will sync when connected.',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),

          // ✅ NEW: Unsynced clients banner - ONLY for current user
          Consumer<QueueProvider>(
            builder: (context, provider, _) {
              // Only show unsynced count for the current user's clients
              final unsyncedCount = provider.clients
                  .where((c) => c.name == username && !c.isSynced)
                  .length;

              if (unsyncedCount == 0) return const SizedBox.shrink();

              return Container(
                padding: const EdgeInsets.all(8),
                color: Colors.orange.shade100,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.sync_problem, color: Colors.orange, size: 16),
                    const SizedBox(width: 8),
                    Text(
                      'Your entry is waiting to sync',
                      style: const TextStyle(
                        color: Colors.orange,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (connectivityService.isOnline) ...[
                      const SizedBox(width: 8),
                      const SizedBox(
                        height: 12,
                        width: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(Colors.orange),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  if (isClient) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: _isUserInRoom
                            ? Colors.green.shade50
                            : Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _isUserInRoom
                              ? Colors.green.shade200
                              : Colors.blue.shade200,
                        ),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: _isUserInRoom
                                    ? Colors.green.shade100
                                    : Colors.blue.shade100,
                                child: Icon(
                                  Icons.person,
                                  color: _isUserInRoom
                                      ? Colors.green.shade700
                                      : Colors.blue.shade700,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _isUserInRoom
                                          ? 'Vous êtes dans cette file'
                                          : 'Se connecter en tant que:',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: _isUserInRoom
                                            ? Colors.green.shade700
                                            : Colors.grey,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      username,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _isLoading ? null : _toggleClientInRoom,
                              icon: _isLoading
                                  ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white),
                                ),
                              )
                                  : Icon(
                                _isUserInRoom
                                    ? Icons.person_remove
                                    : Icons.person_add,
                              ),
                              label: Text(
                                _isLoading
                                    ? 'En cours...'
                                    : _isUserInRoom
                                    ? 'Quitter cette file d\'attente'
                                    : 'Rejoindre cette file d\'attente',
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _isUserInRoom
                                    ? Colors.red
                                    : Colors.blue,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Expanded(
                    child: Consumer<QueueProvider>(
                      builder: (context, provider, _) {
                        if (provider.clients.isEmpty) {
                          return const Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.people_outline,
                                    size: 64, color: Colors.grey),
                                SizedBox(height: 16),
                                Text(
                                  'Aucune personne en attente',
                                  style: TextStyle(
                                      fontSize: 16, color: Colors.grey),
                                ),
                              ],
                            ),
                          );
                        }
                        return ListView.builder(
                          itemCount: provider.clients.length,
                          itemBuilder: (context, index) {
                            final client = provider.clients[index];
                            final isCurrentUser = client.name == username;

                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              color: isCurrentUser ? Colors.blue.shade50 : null,
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: isCurrentUser
                                      ? Colors.blue
                                      : null,
                                  child: Text('${index + 1}'),
                                ),
                                title: Row(
                                  children: [
                                    Flexible(child: Text(client.name)),
                                    if (isCurrentUser) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.blue,
                                          borderRadius:
                                          BorderRadius.circular(12),
                                        ),
                                        child: const Text(
                                          'Vous',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      // ✅ NEW: Sync status indicator - ONLY for current user
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: client.isSynced
                                              ? Colors.green.shade100
                                              : Colors.orange.shade100,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: client.isSynced
                                                ? Colors.green
                                                : Colors.orange,
                                            width: 1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              client.isSynced
                                                  ? Icons.cloud_done
                                                  : Icons.cloud_upload,
                                              size: 10,
                                              color: client.isSynced
                                                  ? Colors.green.shade700
                                                  : Colors.orange.shade700,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              client.isSynced ? 'Synced' : 'Pending',
                                              style: TextStyle(
                                                color: client.isSynced
                                                    ? Colors.green.shade700
                                                    : Colors.orange.shade700,
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                subtitle: Column(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Time: ${_formatDate(client.createdAt)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      client.lat == null ||
                                          client.lng == null
                                          ? '📍 Location not captured'
                                          : '📍 ${client.lat!.toStringAsFixed(4)}, ${client.lng!.toStringAsFixed(4)}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.blueGrey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isClient
                          ? null
                          : () {
                        context.read<QueueProvider>().nextClient();
                      },
                      icon: const Icon(Icons.arrow_forward),
                      label: Text(
                        isClient
                            ? 'Next Client (Agent Only)'
                            : 'Next Client',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                        isClient ? Colors.grey : Colors.green,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  if (isClient)
                    const Padding(
                      padding: EdgeInsets.only(top: 8.0),
                      child: Text(
                        'Only agents can call the next client',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);

    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}