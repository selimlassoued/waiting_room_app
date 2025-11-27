import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Profile {
  final String id;
  final String username;
  final String role;
  final String? waitingRoomId;

  const Profile({
    required this.id,
    required this.username,
    required this.role,
    this.waitingRoomId,
  });

  factory Profile.fromMap(Map<String, dynamic> map) {
    return Profile(
      id: map['id'] as String,
      username: map['username'] ?? map['id'],
      role: map['role'] ?? 'client',
      waitingRoomId: map['waiting_room_id'] as String?,
    );
  }

  bool get isAdmin => role == 'admin';
  bool get isAgent => role == 'agent';
  bool get isClient => role == 'client';
}

class AuthService extends ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;

  User? _currentUser;
  Profile? _userProfile;
  bool _isInitialized = false;

  User? get currentUser => _currentUser;
  Profile? get userProfile => _userProfile;
  bool get isAuthenticated => _currentUser != null;
  bool get isInitialized => _isInitialized;
  bool get isAdmin => _userProfile?.isAdmin ?? false;
  bool get isAgent => _userProfile?.isAgent ?? false;

  AuthService() {
    debugPrint('🔐 AuthService: Constructor called');
    _initialize();
  }

  Future<void> _initialize() async {
    debugPrint('🔐 AuthService: Initializing...');

    final session = _supabase.auth.currentSession;
    _currentUser = session?.user;

    debugPrint('🔐 AuthService: Current user = ${_currentUser?.email ?? "null"}');

    if (_currentUser != null) {
      await _loadUserProfile();
    }

    _isInitialized = true;
    debugPrint('🔐 AuthService: Initialized! isAuthenticated=$isAuthenticated');
    notifyListeners();

    _supabase.auth.onAuthStateChange.listen((data) async {
      final event = data.event;
      debugPrint('🔐 AuthService: Auth event = $event');

      _currentUser = data.session?.user;
      debugPrint('🔐 AuthService: User = ${_currentUser?.email ?? "null"}');

      if (event == AuthChangeEvent.signedIn) {
        debugPrint('🔐 AuthService: User signed in, loading profile...');
        if (_currentUser != null) {
          await _loadUserProfile();
        }
      } else if (event == AuthChangeEvent.signedOut) {
        debugPrint('🔐 AuthService: User signed out');
        _userProfile = null;
      }

      notifyListeners();
    });
  }

  Future<void> _loadUserProfile() async {
    if (_currentUser == null) {
      debugPrint('🔐 AuthService: Cannot load profile - no user');
      return;
    }

    debugPrint('🔐 AuthService: Loading profile for ${_currentUser!.id}...');

    try {
      final data = await _supabase
          .from('profiles')
          .select()
          .eq('id', _currentUser!.id)
          .single();

      _userProfile = Profile.fromMap(data);
      debugPrint('🔐 AuthService: Profile loaded! Role = ${_userProfile!.role}');
      notifyListeners();
    } catch (e) {
      debugPrint('🔐 AuthService: Failed to load profile: $e');

      if (e.toString().contains('0 rows')) {
        debugPrint('🔐 AuthService: No profile found for user ${_currentUser?.id}');
      }
    }
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String username,
  }) async {
    debugPrint('🔐 AuthService: Signing up user: $email');
    await _supabase.auth.signUp(
      email: email,
      password: password,
      data: {'username': username},
    );
    debugPrint('🔐 AuthService: Sign up complete');
  }

  Future<void> signIn(String email, String password) async {
    debugPrint('🔐 AuthService: Signing in user: $email');
    await _supabase.auth.signInWithPassword(
      email: email,
      password: password,
    );
    debugPrint('🔐 AuthService: Sign in complete');
  }

  Future<void> signOut() async {
    debugPrint('🔐 AuthService: Signing out');
    await _supabase.auth.signOut();
  }
}