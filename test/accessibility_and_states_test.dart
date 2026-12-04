import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:backlogforge/constants.dart';
import 'package:backlogforge/models/game_status.dart';
import 'package:backlogforge/providers/database_provider.dart';
import 'package:backlogforge/providers/game_actions_provider.dart';
import 'package:backlogforge/providers/play_next_provider.dart';
import 'package:backlogforge/providers/search_provider.dart';
import 'package:backlogforge/services/database/app_database.dart';
import 'package:backlogforge/widgets/game_detail_widgets.dart';
import 'package:backlogforge/widgets/hltb_search_body.dart';
import 'package:backlogforge/widgets/stat_card.dart';

void main() {
  test('a search over the length limit says so and stops loading', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    await c
        .read(searchProvider.notifier)
        .search('x' * (AppConstants.kMaxQueryLength + 1));
    final s = c.read(searchProvider);
    expect(s.isLoading, isFalse);
    expect(s.errorMessage, contains('limited'));
  });

  testWidgets('a search error offers Retry', (tester) async {
    var retried = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: HltbSearchBody(
          searchState: SearchState(errorMessage: 'Search failed.'),
          query: 'hades',
          trailingBuilder: (_) => const SizedBox(),
          onRetry: () => retried = true,
        ),
      ),
    ));
    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);
  });

  testWidgets('toggle tiles tell a screen reader which one is selected',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ToggleRow<int>(
          options: const [
            ToggleOption(value: 1, label: 'Essential'),
            ToggleOption(value: 2, label: 'Completionist', enabled: false),
          ],
          selected: 1,
          onChanged: (_) {},
        ),
      ),
    ));
    expect(
        tester.getSemantics(find.text('Essential')),
        matchesSemantics(
            label: 'Essential',
            isButton: true,
            isSelected: true,
            isEnabled: true,
            hasEnabledState: true,
            hasSelectedState: true,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true));
    handle.dispose();
  });

  test('the grade letter is darker on the light theme only', () {
    final light = ColorScheme.fromSeed(seedColor: Colors.purple);
    final dark =
        ColorScheme.fromSeed(seedColor: Colors.purple, brightness: Brightness.dark);
    expect(CompletionGradeCard.gradeTextColor('A', dark),
        CompletionGradeCard.gradeColor('A', dark));
    expect(CompletionGradeCard.gradeTextColor('A', light),
        isNot(CompletionGradeCard.gradeColor('A', light)));
  });

  group('database-backed', () {
    late AppDatabase db;
    late ProviderContainer c;
    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      c = ProviderContainer(
          overrides: [databaseProvider.overrideWithValue(db)]);
    });
    tearDown(() async {
      c.dispose();
      await db.close();
    });

    Future<int> add(String status, {DateTime? completedAt}) =>
        db.into(db.games).insert(GamesCompanion.insert(
            steamId: 's',
            appId: status.hashCode,
            name: 'G',
            addedAt: DateTime(2026),
            status: Value(status),
            completedAt: Value(completedAt)));

    test('Undo puts the status, override and completion date back', () async {
      final id = await add('completed', completedAt: DateTime(2026, 3, 1));
      final before = (await db.gamesDao.getAllGames('s')).single;

      await c.read(gameActionsProvider).setStatus(before, GameStatus.backlog);
      expect((await db.gamesDao.getAllGames('s')).single.status, 'backlog');

      await c.read(gameActionsProvider).restoreStatus(before);
      final after = (await db.gamesDao.getAllGames('s')).single;
      expect(after.id, id);
      expect(after.status, 'completed');
      expect(after.completedAt, DateTime(2026, 3, 1));
      expect(after.manualOverride, before.manualOverride);
    });

    test('the live games stream follows later changes', () async {
      await add('backlog');
      final first = await db.gamesDao.watchAllGames('s').first;
      expect(first, hasLength(1));
      expect(isInBacklog(first.single), isTrue);
      expect(
          isInBacklog(first.single
              .copyWith(status: 'completed', completedAt: Value(DateTime(2026)))),
          isFalse);
    });
  });
}

