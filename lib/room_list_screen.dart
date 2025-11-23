import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:waiting_room_app/connectivity_service.dart';
import 'package:waiting_room_app/AddClientScreen.dart';

class RoomListScreen extends StatelessWidget {
  const RoomListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final queueProvider = context.watch<QueueProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Select a Waiting Room'),
        centerTitle: true,
        // NOUVEAU: Bouton pour retourner à l'écran d'ajout de client
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (context) => const AddClientScreen(),
              ),
            );
          },
        ),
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

          return Card(
            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            elevation: 2,
            child: ListTile(
              leading: const Icon(Icons.meeting_room, color: Colors.blue),
              title: Text(
                roomName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                'Location: ${roomLat.toStringAsFixed(4)}, ${roomLng.toStringAsFixed(4)}',
              ),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => WaitingRoomScreen(
                      roomId: roomId,
                      roomName: roomName,
                    ),
                  ),
                );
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

class WaitingRoomScreen extends StatelessWidget {
  final String roomId;
  final String roomName;

  const WaitingRoomScreen({
    super.key,
    required this.roomId,
    required this.roomName,
  });

  @override
  Widget build(BuildContext context) {
    // PARTIE 3.2: Souscription au canal filtré au moment de l'ouverture de l'écran
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<QueueProvider>().subscribeToRoom(roomId);
    });

    final connectivityService = context.watch<ConnectivityService>();
    final TextEditingController nameController = TextEditingController();

    return Scaffold(
      appBar: AppBar(
        title: Text('Queue: $roomName'),
        centerTitle: true,
        // NOUVEAU: Bouton pour retourner à l'écran d'ajout de client
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (context) => const AddClientScreen(),
              ),
            );
          },
        ),
      ),
      body: Column(
        children: [
          // PARTIE 2.3: Bannière d'alerte hors ligne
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
                      style: TextStyle(color: Colors.white)
                  ),
                ],
              ),
            ),

          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: nameController,
                          decoration: const InputDecoration(hintText: 'Enter name'),
                          onSubmitted: (name) {
                            context.read<QueueProvider>().addClient(name);
                            nameController.clear();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          final name = nameController.text;
                          if (name.isNotEmpty) {
                            context.read<QueueProvider>().addClient(name);
                            nameController.clear();
                          }
                        },
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // PARTIE 3.3: Utilisation de ListView.builder pour la scalabilité
                  Expanded(
                    child: Consumer<QueueProvider>(
                      builder: (context, provider, _) {
                        if (provider.clients.isEmpty) {
                          return const Center(child: Text('No one in queue yet...'));
                        }
                        return ListView.builder(
                          itemCount: provider.clients.length,
                          itemBuilder: (context, index) {
                            final client = provider.clients[index];
                            return Card(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              child: ListTile(
                                title: Text(client.name),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Time: ${client.createdAt.toString().split(' ')[0]}',
                                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      client.lat == null || client.lng == null
                                          ? '📍 Location not captured'
                                          : '📍 ${client.lat!.toStringAsFixed(4)}, ${client.lng!.toStringAsFixed(4)}',
                                      style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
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

                  ElevatedButton.icon(
                    onPressed: () {
                      context.read<QueueProvider>().nextClient();
                    },
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Next Client'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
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
}