import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/services/database/app_database.dart';
import 'package:backlogforge/util/completed_years.dart';
import 'support/fixtures.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDb());
  tearDown(() => db.close());

  Future<List<Game>> games() => db.gamesDao.getAllGames('me');

  test('years come newest first with undated games last', () async {
    await insertGame(db,
        appId: 1, status: 'completed', completedAt: DateTime(2024, 5));
    await insertGame(db,
        appId: 2, status: 'completed', completedAt: DateTime(2026, 1));
    await insertGame(db,
        appId: 3, status: 'completed', completedAt: DateTime(2026, 12));
    await insertGame(db, appId: 4, status: 'completed');

    expect(completedYears(await games()), [2026, 2024, kUndatedYear]);
  });

  test('no undated entry when every game has a date', () async {
    await insertGame(db,
        appId: 1, status: 'completed', completedAt: DateTime(2025));
    expect(completedYears(await games()), [2025]);
    expect(completedYears(const []), isEmpty);
  });

  test('filtering by year keeps only that year, null keeps all', () async {
    await insertGame(db,
        appId: 1, status: 'completed', completedAt: DateTime(2024));
    await insertGame(db,
        appId: 2, status: 'completed', completedAt: DateTime(2026));
    await insertGame(db, appId: 3, status: 'completed');
    final all = await games();

    expect(completedIn(all, null), hasLength(3));
    expect(completedIn(all, 2026).single.appId, 2);
    expect(completedIn(all, kUndatedYear).single.appId, 3);
  });

  test('hours played adds up playtime', () async {
    await insertGame(db, appId: 1, playtimeMinutes: 90);
    await insertGame(db, appId: 2, playtimeMinutes: 30);
    expect(hoursPlayed(await games()), 2.0);
  });
}
