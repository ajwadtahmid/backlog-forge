import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/models/steam_game.dart';
import 'package:backlogforge/providers/library_provider.dart';
import 'package:backlogforge/services/database/app_database.dart';
import 'support/fixtures.dart';

const _none = (fetched: 0, noMatch: 0, failed: 0, networkFailed: 0, deferred: 0);

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDb());
  tearDown(() => db.close());

  SteamGame steam(int id, int minutes) =>
      SteamGame(appId: id, name: 'G$id', playtimeMinutes: minutes);

  test('the upsert counts new games and playtime changes', () async {
    await insertGame(db, steamId: 's', appId: 1, playtimeMinutes: 60);
    await insertGame(db, steamId: 's', appId: 2, playtimeMinutes: 30);

    final result = await SyncNotifier.upsertSteamGames(
        db, [steam(1, 90), steam(2, 30), steam(3, 10), steam(4, 0)], 's');

    expect(result.added, 2);
    expect(result.playtimeUpdated, 1);
  });

  test('another user\'s games do not count as known', () async {
    await insertGame(db, steamId: 'other', appId: 1, playtimeMinutes: 60);
    final result =
        await SyncNotifier.upsertSteamGames(db, [steam(1, 60)], 's');
    expect(result.added, 1);
    expect(result.playtimeUpdated, 0);
  });

  test('the summary names what changed and stays quiet when nothing did', () {
    expect(SyncNotifier.buildSyncNotification(0, _none), isNull);
    expect(
        SyncNotifier.buildSyncNotification(0, _none,
            added: 12, playtimeUpdated: 4),
        '12 new games, 4 playtime updates.');
    expect(SyncNotifier.buildSyncNotification(0, _none, added: 1),
        '1 new game.');
    expect(
        SyncNotifier.buildSyncNotification(3, _none, playtimeUpdated: 1),
        '1 playtime update.\n3 games automatically marked completed based on playtime.');
  });
}
