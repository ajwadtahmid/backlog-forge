import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/models/play_style.dart';
import 'package:material_ui/material_ui.dart';
import 'package:backlogforge/models/game_status.dart';
import 'package:backlogforge/services/database/games_dao.dart' show SortMode;
import 'package:backlogforge/services/database/app_database.dart';
import 'package:backlogforge/services/hltb/hltb_names.dart';
import 'package:backlogforge/services/status_calculator.dart';
import 'package:backlogforge/util/number_format.dart';
import 'package:backlogforge/widgets/dialogs/game_detail_dialogs.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('Edit Time to Beat', () {
    HltbDialogResult? result;

    Future<void> open(WidgetTester tester,
        {double? essential, double? extended, double? completionist}) async {
      result = null;
      await tester.pumpWidget(_host(Builder(
        builder: (ctx) => TextButton(
          onPressed: () async => result = await showDialog<HltbDialogResult>(
            context: ctx,
            builder: (_) => HltbDialog(
                essential: essential,
                extended: extended,
                completionist: completionist),
          ),
          child: const Text('open'),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, int field, String text) async {
      await tester.enterText(find.byType(TextField).at(field), text);
    }

    testWidgets('rejects zero, negative and absurd hours with a message',
        (tester) async {
      await open(tester);
      for (final bad in ['0', '-5', 'abc', 'Infinity', '99999999']) {
        await type(tester, 0, bad);
        await tester.tap(find.text('Save'));
        await tester.pump();
        expect(find.byType(HltbDialog), findsOneWidget, reason: bad);
        expect(find.textContaining('Enter hours above 0'), findsOneWidget,
            reason: bad);
      }
      expect(result, isNull);
    });

    testWidgets('a comma is a decimal mark and a blank field clears it',
        (tester) async {
      await open(tester, essential: 5, extended: 8);
      await type(tester, 0, '12,5');
      await type(tester, 1, '');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result?.essential, 12.5);
      expect(result?.extended, isNull);
    });

    testWidgets('saving without a change returns the exact stored values',
        (tester) async {
      await open(tester, essential: 8.37, extended: 10.0);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result?.essential, 8.37);
      expect(result?.extended, 10.0);
    });
  });

  test('a comma decimal parses', () {
    expect(parseDecimal('1,5'), 1.5);
    expect(parseDecimal(' 2.25 '), 2.25);
    expect(parseDecimal('x'), isNull);
  });

  test('a zero estimate does not complete a game', () {
    final g = Game(
      id: 1,
      steamId: 's',
      appId: 1,
      name: 'G',
      playtimeMinutes: 600,
      essentialHours: 0,
      extendedHours: 20,
      status: 'backlog',
      addedAt: DateTime(2026),
      manualOverride: false,
      hltbVerified: false,
    );
    expect(calculateStatus(g, PlayStyle.essential),
        GameStatus.backlog);
  });

  group('name matching', () {
    test('non-Latin titles keep their letters', () {
      expect(HltbNames.normalise('Pokémon: 日本語!'), 'pokémon 日本語');
      expect(HltbNames.similarity('日本語', 'ひらがな'), lessThan(1.0));
    });

    test('two names with nothing comparable are not a match', () {
      expect(HltbNames.similarity('™', '®'), 0.0);
    });
  });

  group('sorting', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('games with equal sort keys come out in a stable name order',
        () async {
      final same = DateTime(2026, 1, 1);
      for (final name in ['Charlie', 'Alpha', 'Bravo']) {
        await db.into(db.games).insert(GamesCompanion.insert(
            steamId: 's',
            appId: name.codeUnitAt(0),
            name: name,
            addedAt: same,
            playtimeMinutes: const Value(0)));
      }
      final list = await db.gamesDao
          .watchBacklogSorted(SortMode.neglected, 's')
          .first;
      expect([for (final g in list) g.name], ['Alpha', 'Bravo', 'Charlie']);
    });
  });
}
