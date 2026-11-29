import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/steam_service.dart';
import 'auth_provider.dart';
import 'theme_provider.dart' show sharedPrefsProvider;

/// Looks up a Steam display name. A provider so tests can swap in a fake.
final steamNameFetcherProvider = Provider<Future<String?> Function(String)>(
  (_) => SteamService().getPersonaName,
);

String _cacheKey(String steamId) => 'steam_name_$steamId';

/// The signed-in player's Steam display name, or null (guest, signed out,
/// offline and never fetched). Shown in Settings in place of "Steam Account".
///
/// The last name seen is kept on the device, keyed by Steam ID, so Settings
/// shows it at once and offline. It is refreshed in the background, and the new
/// name appears the next time Settings loads.
final steamNameProvider = FutureProvider<String?>((ref) async {
  final steamId = ref.watch(authProvider).asData?.value.steamId;
  if (steamId == null || steamId == AuthNotifier.guestSteamId) return null;

  final prefs = ref.read(sharedPrefsProvider);
  final fetch = ref.read(steamNameFetcherProvider);
  final cached = prefs.getString(_cacheKey(steamId));

  Future<String?> refresh() async {
    final name = await fetch(steamId);
    if (name != null && name != cached) {
      await prefs.setString(_cacheKey(steamId), name);
    }
    return name;
  }

  if (cached != null) {
    unawaited(refresh().catchError((_) => null));
    return cached;
  }
  return refresh();
});
