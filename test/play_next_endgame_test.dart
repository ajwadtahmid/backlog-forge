import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/providers/play_next_provider.dart';
import 'package:backlogforge/services/database/app_database.dart';

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> add(int id, {double? hours, required int minutes}) =>
      db.into(db.games).insert(GamesCompanion.insert(
            steamId: 'me',
            appId: id,
            name: 'G$id',
            addedAt: DateTime(2026),
            playtimeMinutes: Value(minutes),
            essentialHours: Value(hours),
          ));

  Future<List<String>> pick(EndgameView v, [double threshold = 0.5]) async {
    final pool = await db.gamesDao.getAllGames('me');
    return [
      for (final g in PlayNextNotifier.pickEndgame(pool, v, threshold)) g.name,
    ];
  }

  test('Almost Done leaves out games already at or past their estimate',
      () async {
    await add(1, hours: 10, minutes: 540); // 90%, 1h left  -> shown
    await add(2, hours: 10, minutes: 600); // 100%          -> hidden
    await add(3, hours: 10, minutes: 900); // 150%          -> hidden
    await add(4, hours: 10, minutes: 597); // 0.05h left    -> hidden
    await add(5, hours: 10, minutes: 300); // 50%, 5h left  -> shown
    expect(await pick(EndgameView.almostDone), ['G1', 'G5']);
  });

  test('Almost Done still respects the slider threshold', () async {
    await add(1, hours: 10, minutes: 540); // 90%
    await add(2, hours: 10, minutes: 300); // 50%
    expect(await pick(EndgameView.almostDone, 0.8), ['G1']);
  });

  test('Quickest needs at least half an hour left', () async {
    await add(1, hours: 10, minutes: 0); //   10h left
    await add(2, hours: 3, minutes: 120); //  1h left
    await add(3, hours: 3, minutes: 150); //  0.5h left (boundary, shown)
    await add(4, hours: 3, minutes: 160); //  ~0.33h left -> hidden
    await add(5, hours: 3, minutes: 179); //  0.02h left  -> hidden
    await add(6, hours: 3, minutes: 400); //  past it     -> hidden
    expect(await pick(EndgameView.quickest), ['G3', 'G2', 'G1']);
  });

  test('games with a missing or zero estimate are left out of both views',
      () async {
    await add(1, hours: null, minutes: 600);
    await add(2, hours: 0, minutes: 600);
    await add(3, hours: 4, minutes: 120); // valid: 50%, 2h left
    expect(await pick(EndgameView.almostDone), ['G3']);
    expect(await pick(EndgameView.quickest), ['G3']);
  });
}
