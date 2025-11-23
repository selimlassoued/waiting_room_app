import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:logger/logger.dart';
// NOUVEAU: Import du service de connectivité
import 'package:waiting_room_app/connectivity_service.dart';
// MODIFICATION: Import de l'écran d'ajout de client au lieu de room_list_screen
import 'package:waiting_room_app/AddClientScreen.dart';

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
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: connectivityService),
        ChangeNotifierProvider(
          create: (context) => QueueProvider(
            connectivityService: connectivityService,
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
      // MODIFICATION: La première page est maintenant AddClientScreen
      // Le flux automatique: AddClientScreen → WaitingRoomScreen
      home: const AddClientScreenWrapper(),
    );
  }
}

// Wrapper pour charger les waiting rooms au démarrage
class AddClientScreenWrapper extends StatelessWidget {
  const AddClientScreenWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final queueProvider = context.watch<QueueProvider>();

    // Attendre que les waiting rooms soient chargées
    if (queueProvider.rooms.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Waiting Room'),
          centerTitle: true,
        ),
        body: const Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return const AddClientScreen();
  }
}