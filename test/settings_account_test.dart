import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:backlogforge/providers/auth_provider.dart';
import 'package:backlogforge/providers/database_provider.dart';
import 'package:backlogforge/providers/steam_profile_provider.dart';
import 'package:backlogforge/providers/theme_provider.dart';
import 'package:backlogforge/screens/tabs/settings_tab.dart';
import 'package:backlogforge/services/database/app_database.dart';

const _steamId = '76561197960287930';

class _Auth extends AuthNotifier {
  _Auth(this.id);
  final String id;
  @override
  Future<AuthState> build() async => AuthState.signedIn(id);
}

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> open(
    WidgetTester tester, {
    String id = _steamId,
    Future<String?> Function(String)? fetch,
  }) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPrefsProvider.overrideWithValue(prefs),
        authProvider.overrideWith(() => _Auth(id)),
        steamNameFetcherProvider.overrideWithValue(fetch ?? (_) async => null),
      ],
      child: const MaterialApp(home: Scaffold(body: SettingsTab())),
    ));
    await tester.pump();
    await tester.pump();
    // Unmount first so Drift's stream-cleanup timer is not left pending.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
      await db.close();
    });
  }

  testWidgets('shows the Steam name instead of the generic label',
      (tester) async {
    await open(tester, fetch: (_) async => 'Gabe');
    expect(find.text('Gabe'), findsOneWidget);
    expect(find.text('Steam Account'), findsNothing);
    expect(find.text(_steamId), findsOneWidget);
  });

  testWidgets('falls back to "Steam Account" when the name is unavailable',
      (tester) async {
    await open(tester);
    expect(find.text('Steam Account'), findsOneWidget);
    expect(find.text(_steamId), findsOneWidget);
  });

  testWidgets('a name saved earlier shows at once, even offline',
      (tester) async {
    await prefs.setString('steam_name_$_steamId', 'Saved Name');
    await open(tester);
    expect(find.text('Saved Name'), findsOneWidget);
  });

  testWidgets('guests see Guest Mode and no Steam ID', (tester) async {
    await open(tester, id: AuthNotifier.guestSteamId);
    expect(find.text('Guest Mode'), findsOneWidget);
    expect(find.text('Steam ID'), findsNothing);
  });

  testWidgets('the copy button copies the ID and confirms it', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await open(tester);
    await tester.tap(find.byTooltip('Copy Steam ID'));
    await tester.pump();

    expect(copied, _steamId);
    expect(find.text('Steam ID copied'), findsOneWidget);
  });

  testWidgets('a newer name replaces the saved one without a restart',
      (tester) async {
    await prefs.setString('steam_name_$_steamId', 'Old Name');
    await open(tester, fetch: (_) async => 'New Name');
    await tester.pump();
    await tester.pump();
    expect(find.text('New Name'), findsOneWidget);
    expect(find.text('Old Name'), findsNothing);
  });
}
