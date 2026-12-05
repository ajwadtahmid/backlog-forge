/// Helpers shared by the tests, so a change to the schema or to sign-in state
/// is made once.
library;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:backlogforge/providers/auth_provider.dart';
import 'package:backlogforge/services/database/app_database.dart';

/// A fresh in-memory database.
AppDatabase memoryDb() => AppDatabase.forTesting(NativeDatabase.memory());

/// An [AuthNotifier] that is signed in as [id] without touching secure storage.
class FakeAuth extends AuthNotifier {
  FakeAuth([this.id = 'me']);
  final String id;

  @override
  Future<AuthState> build() async => AuthState.signedIn(id);
}

/// An [AuthNotifier] that is signed out.
class FakeSignedOut extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState.signedOut();
}

/// Inserts a game row and returns its id. [appId] must be unique per
/// [steamId]; everything else defaults to a plain backlog game.
Future<int> insertGame(
  AppDatabase db, {
  required int appId,
  String steamId = 'me',
  String name = 'Test Game',
  int playtimeMinutes = 0,
  double? essentialHours,
  double? extendedHours,
  double? completionistHours,
  String status = 'backlog',
  bool manualOverride = false,
  int? rating,
  String? notes,
  DateTime? addedAt,
  DateTime? completedAt,
  DateTime? lastPlayedAt,
  String? playStyle,
  DateTime? hltbAttemptedAt,
  int? hltbGameId,
}) =>
    db.into(db.games).insert(GamesCompanion.insert(
          steamId: steamId,
          appId: appId,
          name: name,
          playtimeMinutes: Value(playtimeMinutes),
          essentialHours: Value(essentialHours),
          extendedHours: Value(extendedHours),
          completionistHours: Value(completionistHours),
          status: Value(status),
          manualOverride: Value(manualOverride),
          rating: Value(rating),
          notes: Value(notes),
          addedAt: addedAt ?? DateTime(2024, 1, 1),
          completedAt: Value(completedAt),
          lastPlayedAt: Value(lastPlayedAt),
          playStyle: Value(playStyle),
          hltbAttemptedAt: Value(hltbAttemptedAt),
          hltbGameId: Value(hltbGameId),
        ));
