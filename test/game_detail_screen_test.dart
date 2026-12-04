import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:backlogforge/models/game_status.dart';
import 'package:backlogforge/providers/auth_provider.dart';
import 'package:backlogforge/providers/database_provider.dart';
import 'package:backlogforge/providers/theme_provider.dart';
import 'package:backlogforge/screens/game_detail_screen.dart';
import 'package:backlogforge/services/database/app_database.dart';


const _steamId = '76561190000000001';


class _FakeAuth extends AuthNotifier {
  _FakeAuth([this.id = _steamId]);
  final String id;

  @override
  Future<AuthState> build() async => AuthState.signedIn(id);
}

void main() {
  group('game detail screen', () {
    late AppDatabase db;
    late int id;

    Future<void> open(WidgetTester tester,
        {String signedInAs = _steamId, int? appId}) async {
      SharedPreferences.setMockInitialValues({});
      if (appId != null) {
        await (db.update(db.games)..where((g) => g.id.equals(id)))
            .write(GamesCompanion(appId: Value(appId)));
      }
      final prefs = await SharedPreferences.getInstance();
      final game = await (db.select(db.games)..where((g) => g.id.equals(id)))
          .getSingle();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sharedPrefsProvider.overrideWithValue(prefs),
          authProvider.overrideWith(() => _FakeAuth(signedInAs)),
        ],
        child: MaterialApp(home: GameDetailScreen(game: game)),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> unmount(WidgetTester tester) async {
      // Unmount before the database closes, or its streams error on shutdown.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    }

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      id = await db.into(db.games).insert(GamesCompanion.insert(
            steamId: _steamId,
            appId: -1,
            name: 'Test Game',
            addedAt: DateTime(2026),
            essentialHours: const Value(10),
            extendedHours: const Value(20),
          ));
    });
    tearDown(() => db.close());

    group('Sync from Steam button', () {
      Future<void> check(WidgetTester tester,
          {required String as, required int appId, required bool shown}) async {
        await open(tester, signedInAs: as, appId: appId);
        expect(find.byTooltip('Sync from Steam'),
            shown ? findsOneWidget : findsNothing);
        await unmount(tester);
      }

      testWidgets('is hidden for a guest, even on a Steam game', (tester) async {
        await check(tester, as: 'guest_user', appId: 620, shown: false);
      });

      testWidgets('is shown to a signed-in user on a Steam game', (tester) async {
        await check(tester, as: _steamId, appId: 620, shown: true);
      });

      testWidgets('is hidden for a hand-added game', (tester) async {
        await check(tester, as: _steamId, appId: -3, shown: false);
      });
    });

    testWidgets('a status change made elsewhere shows up on the open screen',
        (tester) async {
      await open(tester);
      expect(find.text('Backlog'), findsOneWidget);

      // A sync or bulk action marks it completed while the screen is open.
      await (db.update(db.games)..where((g) => g.id.equals(id)))
          .write(GamesCompanion(status: Value(GameStatus.completed.name)));
      await tester.pumpAndSettle();

      Color? fill(String label) => (tester
              .widget<AnimatedContainer>(find
                  .ancestor(
                      of: find.text(label),
                      matching: find.byType(AnimatedContainer))
                  .first)
              .decoration as BoxDecoration)
          .color;
      final primary =
          Theme.of(tester.element(find.text('Completed'))).colorScheme.primary;
      expect(fill('Completed'), primary);
      expect(fill('Backlog'), Colors.transparent);
      await unmount(tester);
    });

    testWidgets('the rating is written once, with the final position',
        (tester) async {
      await open(tester);
      final slider = find.byType(Slider);
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();

      Future<int?> savedRating() async => (await (db.select(db.games)
                ..where((x) => x.id.equals(id)))
              .getSingle())
          .rating;

      final rect = tester.getRect(slider);
      final g = await tester.startGesture(rect.center);
      for (var i = 1; i <= 8; i++) {
        await g.moveBy(const Offset(30, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      // Mid-drag the slider and the "n/10" label follow the finger, but nothing
      // has been written yet: no write per notch passed.
      expect(await savedRating(), isNull);
      expect(find.text('Not set'), findsNothing);

      await g.moveTo(Offset(rect.right + 50, rect.center.dy));
      await tester.pump(const Duration(milliseconds: 16));
      await g.up();
      await tester.pumpAndSettle();

      final row = await (db.select(db.games)..where((x) => x.id.equals(id)))
          .getSingle();
      expect(row.rating, 10);
      expect(find.text('10/10'), findsOneWidget);
      await unmount(tester);
    });
  });
}
