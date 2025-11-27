import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:waiting_room_app/queue_provider.dart';
import 'package:logger/logger.dart';
import 'package:waiting_room_app/connectivity_service.dart';
import 'package:waiting_room_app/auth_service.dart';
import 'package:waiting_room_app/AuthScreen.dart';
import 'package:waiting_room_app/AddClientScreen.dart';
import 'package:waiting_room_app/admin_dashboard_screen.dart';
import 'package:waiting_room_app/agent_room_manager_screen.dart';

final logger = Logger();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: ".env");

  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL']!,
    anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
  );

  final connectivityService = ConnectivityService();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthService()),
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
      title: 'Secure Waiting Room',
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final authService = context.watch<AuthService>();

    logger.d('🚪 AuthGate: isInitialized=${authService.isInitialized}, '
        'isAuthenticated=${authService.isAuthenticated}, '
        'hasProfile=${authService.userProfile != null}');

    if (!authService.isInitialized) {
      logger.d('🚪 AuthGate: Waiting for initialization...');
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Initializing...'),
            ],
          ),
        ),
      );
    }

    if (!authService.isAuthenticated) {
      logger.d('🚪 AuthGate: Not authenticated, showing AuthScreen');
      return const AuthScreen();
    }

    if (authService.userProfile == null) {
      logger.d('🚪 AuthGate: Authenticated but no profile, loading...');
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Loading profile...'),
            ],
          ),
        ),
      );
    }

    final profile = authService.userProfile!;
    logger.d('🚪 AuthGate: Routing to ${profile.role} screen');

    if (profile.isAdmin) {
      return const AdminDashboardScreen();
    } else if (profile.isAgent) {
      return const AgentRoomManagerScreen();
    } else {
      return const AddClientScreenWrapper();
    }
  }
}

class AddClientScreenWrapper extends StatefulWidget {
  const AddClientScreenWrapper({super.key});

  @override
  State<AddClientScreenWrapper> createState() => _AddClientScreenWrapperState();
}

class _AddClientScreenWrapperState extends State<AddClientScreenWrapper> {
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadRooms();
  }

  Future<void> _loadRooms() async {
    try {
      await context.read<QueueProvider>().fetchWaitingRooms();
      if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load waiting rooms: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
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

    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Error'),
          centerTitle: true,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(_errorMessage!),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _isLoading = true;
                    _errorMessage = null;
                  });
                  _loadRooms();
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return const AddClientScreen();
  }
}