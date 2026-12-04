import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:backlogforge/providers/auth_provider.dart';
import 'package:backlogforge/providers/database_provider.dart';
import 'package:backlogforge/screens/tabs/game_list_tab_shared.dart';
import 'package:backlogforge/screens/tabs/play_next_tab.dart';
import 'package:backlogforge/services/database/app_database.dart';
import 'package:backlogforge/widgets/pick_card.dart';

Widget _host(Widget child, {double scale = 1.0, Size size = const Size(360, 640)}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: Scaffold(body: child),
      ),
    );

class _Auth extends AuthNotifier {
  @override
  Future<AuthState> build() async => const AuthState.signedIn('me');
}

void main() {
  testWidgets('Play Next scrolls instead of overflowing at 2x text',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        authProvider.overrideWith(_Auth.new),
      ],
      child: _host(const PlayNextTab(), scale: 2.0),
    ));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byType(CustomScrollView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('Play Next fits a landscape phone without overflow',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        authProvider.overrideWith(_Auth.new),
      ],
      child: _host(const PlayNextTab(), size: const Size(780, 330)),
    ));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('the multi-select bar keeps every action at 2x text',
      (tester) async {
    var tapped = '';
    await tester.pumpWidget(_host(
      Align(
        alignment: Alignment.bottomCenter,
        child: BulkActionBar(
          selectedCount: 2,
          onCancel: () {},
          actions: [
            for (final l in ['Complete', 'Playing', 'Not playing'])
              BulkAction(
                  icon: Icons.check,
                  label: l,
                  shortLabel: l,
                  onPressed: () => tapped = l),
          ],
        ),
      ),
      scale: 2.0,
    ));
    expect(tester.takeException(), isNull);
    // Icons only at large text; each action is still reachable and labelled.
    expect(find.byIcon(Icons.check), findsNWidgets(3));
    await tester.tap(find.byIcon(Icons.check).last);
    expect(tapped, 'Not playing');
  });

  testWidgets('a pick card keeps each detail whole', (tester) async {
    final game = Game(
      id: 1,
      steamId: 'me',
      appId: 1,
      name: 'Hades',
      playtimeMinutes: 0,
      status: 'backlog',
      addedAt: DateTime(2026),
      manualOverride: false,
      hltbVerified: false,
    );
    await tester.pumpWidget(_host(PickCard(
        game: game,
        subtitle: 'Not played in 21 days  |  0% completed  |  ~44.3h left')));
    expect(find.text('Not played in 21 days'), findsOneWidget);
    expect(find.text('0% completed'), findsOneWidget);
    expect(find.text('~44.3h left'), findsOneWidget);
  });
}
