import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../services/app_logger.dart';
import './database_provider.dart';

/// Represents the user's authentication state: either signed out or signed in with a Steam ID.
sealed class AuthState {
  const AuthState();
  const factory AuthState.signedOut() = _SignedOut;
  const factory AuthState.signedIn(String steamId) = _SignedIn;

  bool get isSignedIn => this is _SignedIn;

  String? get steamId => switch (this) {
    _SignedIn s => s.steamId,
    _ => null,
  };
}

class _SignedOut extends AuthState {
  const _SignedOut();
}

class _SignedIn extends AuthState {
  @override
  final String steamId;
  const _SignedIn(this.steamId);
}

/// Manages authentication state, loading persisted session on startup and handling sign-in/sign-out.
class AuthNotifier extends AsyncNotifier<AuthState> {
  static const _steamIdKey = 'steam_id';
  static const guestSteamId = 'guest_user';
  final _secureStorage = const FlutterSecureStorage();

  @override
  Future<AuthState> build() async {
    try {
      final steamId = await _secureStorage.read(key: _steamIdKey);
      if (steamId == null) return const AuthState.signedOut();
      // The stored id can outlive the database (an iOS reinstall keeps
      // Keychain items), so make sure this user has a settings row.
      try {
        await ref.read(databaseProvider).settingsDao.seedIfAbsent(steamId);
      } catch (e) {
        AppLogger.instance.warning('Could not seed settings on start-up: $e');
      }
      return AuthState.signedIn(steamId);
    } catch (e) {
      // Secure storage may fail during cipher migration on first launch.
      AppLogger.instance.warning('Could not read the saved sign-in: $e');
      return const AuthState.signedOut();
    }
  }

  /// Persists the Steam ID to secure storage, seeds settings for this user if
  /// this is their first sign-in, then updates auth state. A failure goes to
  /// [signInErrorProvider]: the auth state itself must keep any session that
  /// already exists, because the router treats an error state as signed out.
  Future<void> completeSignIn(String steamId) async {
    try {
      await _secureStorage.write(key: _steamIdKey, value: steamId);
      final db = ref.read(databaseProvider);
      await db.settingsDao.seedIfAbsent(steamId);
      ref.read(signInErrorProvider.notifier).clear();
      state = AsyncValue.data(AuthState.signedIn(steamId));
    } catch (e) {
      setError('Failed to sign in: $e');
    }
  }

  /// Reports that Steam's redirect did not check out.
  void failSignIn() => setError('Invalid Steam redirect — please try again.');

  /// Reports a network or system failure during sign-in. Shown by the sign-in
  /// screens; never changes who is signed in.
  void setError(String message) =>
      ref.read(signInErrorProvider.notifier).set(message);

  /// Clears the auth token only. User data stays in the DB so re-signing in
  /// is instant, and other users' data is unaffected.
  Future<void> signOut() async {
    await _secureStorage.delete(key: _steamIdKey);
    ref.read(signInErrorProvider.notifier).clear();
    state = const AsyncValue.data(AuthState.signedOut());
  }
}

/// Provides authentication state across the app, handling async initialization with loading/error states.
final authProvider = AsyncNotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

/// The message from the last failed Steam sign-in, or null. Kept apart from
/// [authProvider] so a failed attempt never signs a guest out.
class SignInErrorNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String message) => state = message;
  void clear() => state = null;
}

final signInErrorProvider =
    NotifierProvider<SignInErrorNotifier, String?>(SignInErrorNotifier.new);
