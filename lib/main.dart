// main.dart
/*import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:logger/logger.dart';
// NOUVEAU: Import du service de connectivité
import 'package:waiting_room_app/connectivity_service.dart';

final logger = Logger();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: ".env");

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL']!,
    anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
  );

  try {
    final session = await Supabase.instance.client.auth.signInAnonymously();
    logger.i('Signed in anonymously as user: ${session.user?.id}');
  } catch (e) {
    logger.e('Failed to sign in', error: e);
  }

  // NOUVEAU: Création de l'instance du service de connectivité
  final connectivityService = ConnectivityService();

  runApp(
    MultiProvider( // Utiliser MultiProvider pour gérer les deux providers
      providers: [
        // 1. Fournir le service de connectivité
        ChangeNotifierProvider.value(value: connectivityService), 

        // 2. Fournir le QueueProvider, en lui INJECTANT le service de connectivité
        ChangeNotifierProvider(
          create: (context) => QueueProvider(
            connectivityService: connectivityService, // Injection de dépendance
          ),
        ),
      ],
      child: const WaitingRoomApp(),
    ),
  );
}

class WaitingRoomApp extends StatelessWidget {
  const WaitingRoomApp({super.key});

  @override
  Widget build(BuildContext context) {
    // 1. Écouter l'état de la connexion
    final connectivityService = context.watch<ConnectivityService>();
    final TextEditingController nameController = TextEditingController();

    return MaterialApp(
      title: 'Waiting Room',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: Scaffold(
        appBar: AppBar(
          title: const Text('Waiting Room'),
          centerTitle: true,
          // Ici, vous pourriez ajouter une icône pour l'état de la connexion si vous le souhaitez
        ),
        body: Column( // Remplacer le Padding par une Column pour placer la bannière au-dessus
          children: [
            // 2. Bannière d'alerte hors ligne
            if (!connectivityService.isOnline) // Afficher si isOnline est false [cite: 124]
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

            // 3. Contenu principal de la page (le Padding doit englober le reste)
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
                                        client.createdAt.toString().split(' ')[0],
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
      ),
    );
  }
}*/
// lib/main.dart (Corrigé)
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:logger/logger.dart';
// NOUVEAU: Import du service de connectivité
import 'package:waiting_room_app/connectivity_service.dart';
// NOUVEAU: Import de l'écran de sélection de salles
import 'package:waiting_room_app/room_list_screen.dart';

final logger = Logger();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: ".env");

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL']!,
    anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
  );

  try {
    final session = await Supabase.instance.client.auth.signInAnonymously();
    logger.i('Signed in anonymously as user: ${session.user?.id}');
  } catch (e) {
    logger.e('Failed to sign in', error: e);
  }

  final connectivityService = ConnectivityService();

  runApp(
    MultiProvider( // Utiliser MultiProvider pour gérer les deux providers
      providers: [
        ChangeNotifierProvider.value(value: connectivityService),

        ChangeNotifierProvider(
          create: (context) => QueueProvider(
            connectivityService: connectivityService, // Injection de dépendance
          ),
        ),
      ],
      child: const WaitingRoomApp(),
    ),
  );
}

class WaitingRoomApp extends StatelessWidget {
  const WaitingRoomApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Waiting Room',
      theme: ThemeData(primarySwatch: Colors.blue),
      // CORRECTION: La page d'accueil est maintenant l'écran de sélection des salles.
      // L'UI de la file d'attente est dans WaitingRoomScreen, navigué depuis RoomListScreen.
      home: const RoomListScreen(),
    );
  }
}