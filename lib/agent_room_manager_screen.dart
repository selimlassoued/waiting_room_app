import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:waiting_room_app/auth_service.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AgentRoomManagerScreen extends StatefulWidget {
  const AgentRoomManagerScreen({super.key});

  @override
  State<AgentRoomManagerScreen> createState() => _AgentRoomManagerScreenState();
}

class _AgentRoomManagerScreenState extends State<AgentRoomManagerScreen> {
  final SupabaseClient _supabase = Supabase.instance.client;
  Map<String, dynamic>? _assignedRoom;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAgentData();
  }

  Future<void> _loadAgentData() async {
    setState(() => _isLoading = true);

    try {
      final authService = context.read<AuthService>();
      final roomId = authService.userProfile?.waitingRoomId;

      if (roomId == null) {
        setState(() => _isLoading = false);
        return;
      }

      // Charger les détails de la salle assignée
      final queueProvider = context.read<QueueProvider>();
      await queueProvider.fetchWaitingRooms();

      _assignedRoom = queueProvider.rooms.firstWhere(
            (r) => r['id'] == roomId,
        orElse: () => {},
      );

      // S'abonner aux clients de cette salle
      queueProvider.subscribeToRoom(roomId);

      setState(() => _isLoading = false);
    } catch (e) {
      debugPrint('Error loading agent data: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _callNextClient(BuildContext context) async {
    final queueProvider = context.read<QueueProvider>();

    if (queueProvider.clients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No clients in queue')),
      );
      return;
    }

    final nextClient = queueProvider.clients.first;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Call Next Client'),
        content: Text('Call ${nextClient.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
            ),
            child: const Text('Call'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await queueProvider.nextClient();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${nextClient.name} has been called')),
        );
      }
    }
  }

  Future<void> _removeClient(BuildContext context, String clientId, String clientName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove Client'),
        content: Text('Remove $clientName from the queue?'),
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

    if (confirm == true && mounted) {
      final success = await context.read<QueueProvider>().removeClient(clientId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? '$clientName has been removed'
                  : 'Failed to remove $clientName',
            ),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();
    final queueProvider = context.watch<QueueProvider>();

    // Vérifier si l'agent a une salle assignée
    if (authService.userProfile?.waitingRoomId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Agent Dashboard')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.warning, size: 64, color: Colors.orange),
              const SizedBox(height: 16),
              const Text(
                'No room assigned',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text('Contact an administrator to assign you a room'),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => authService.signOut(),
                icon: const Icon(Icons.logout),
                label: const Text('Sign Out'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_assignedRoom?['name'] ?? 'Agent Dashboard'),
        actions: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Chip(
              label: const Text('Agent'),
              avatar: const Icon(Icons.badge, size: 16),
              backgroundColor: Colors.blue.shade100,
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
          // Statistiques
          Container(
            padding: const EdgeInsets.all(16),
            color: Colors.blue.shade50,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatCard(
                  'Waiting',
                  '${queueProvider.clients.length}',
                  Icons.people,
                  Colors.blue,
                ),
                _buildStatCard(
                  'Next',
                  queueProvider.clients.isNotEmpty ? '1' : '0',
                  Icons.person,
                  Colors.green,
                ),
              ],
            ),
          ),

          // Bouton d'appel principal
          if (queueProvider.clients.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton.icon(
                  onPressed: () => _callNextClient(context),
                  icon: const Icon(Icons.phone, size: 24),
                  label: Text(
                    'Call ${queueProvider.clients.first.name}',
                    style: const TextStyle(fontSize: 18),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ),

          const Divider(),

          // Liste des clients
          Expanded(
            child: queueProvider.clients.isEmpty
                ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.inbox, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No clients waiting',
                    style: TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                ],
              ),
            )
                : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: queueProvider.clients.length,
              itemBuilder: (context, index) {
                final client = queueProvider.clients[index];
                final isNext = index == 0;

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  elevation: isNext ? 4 : 1,
                  color: isNext ? Colors.green.shade50 : null,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: isNext ? Colors.green : Colors.blue,
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(
                      client.name,
                      style: TextStyle(
                        fontWeight: isNext ? FontWeight.bold : FontWeight.normal,
                        fontSize: 16,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(
                          'Added: ${_formatDate(client.createdAt)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        if (client.lat != null && client.lng != null)
                          Text(
                            '📍 ${client.lat!.toStringAsFixed(4)}, ${client.lng!.toStringAsFixed(4)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (client.lat != null && client.lng != null)
                          const Icon(
                            Icons.location_on,
                            color: Colors.green,
                            size: 20,
                          ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => _removeClient(
                            context,
                            client.id,
                            client.name,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Icon(icon, size: 32, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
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