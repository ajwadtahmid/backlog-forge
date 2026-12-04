import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/providers/auth_provider.dart';
import 'package:backlogforge/providers/database_provider.dart';
import 'package:backlogforge/providers/play_next_provider.dart';
import 'package:backlogforge/services/database/app_database.dart';
import 'package:backlogforge/services/steam_auth_service.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)]);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  group('a stored sign-in with a new database', () {
    test('gets its settings row on start-up', () async {
      FlutterSecureStorage.setMockInitialValues({'steam_id': '7656'});

      final auth = await container.read(authProvider.future);

      expect(auth.steamId, '7656');
      expect((await db.settingsDao.read('7656')).theme, 'dark');
    });
  });

  group('a failed sign-in', () {
    test('keeps the guest signed in and reports the reason separately',
        () async {
      FlutterSecureStorage.setMockInitialValues(
          {'steam_id': AuthNotifier.guestSteamId});
      await container.read(authProvider.future);

      container.read(authProvider.notifier).setError('Steam said no');

      expect(container.read(authProvider).asData?.value.steamId,
          AuthNotifier.guestSteamId);
      expect(container.read(signInErrorProvider), 'Steam said no');
    });

    test('Dismiss clears the message instead of raising it again', () async {
      FlutterSecureStorage.setMockInitialValues({});
      await container.read(authProvider.future);
      container.read(authProvider.notifier).failSignIn();
      expect(container.read(signInErrorProvider), contains('Invalid Steam'));

      container.read(signInErrorProvider.notifier).clear();

      expect(container.read(signInErrorProvider), isNull);
      expect(container.read(authProvider).asData?.value.isSignedIn, isFalse);
    });

    test('a later success clears the old message', () async {
      FlutterSecureStorage.setMockInitialValues({});
      await container.read(authProvider.future);
      container.read(authProvider.notifier).setError('old');

      await container.read(authProvider.notifier).completeSignIn('7656');

      expect(container.read(signInErrorProvider), isNull);
      expect(container.read(authProvider).asData?.value.steamId, '7656');
    });
  });

  test('Play Next starts over when the signed-in account changes', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await container.read(authProvider.future);
    container.listen(playNextProvider, (_, _) {});
    container.read(playNextProvider.notifier).setMethod(FindMethod.endgame);
    expect(container.read(playNextProvider).method, FindMethod.endgame);

    await container.read(authProvider.notifier).completeSignIn('7656');

    expect(container.read(playNextProvider).method, FindMethod.shuffle);
  });

  test('abandoning a loopback sign-in frees its port', () async {
    final svc = SteamAuthService();
    final url = await svc.buildLoginUrl();
    final port = Uri.parse(url.queryParameters['openid.realm']!).port;
    final waiting = svc.awaitRedirect().then((_) {}, onError: (_) {});

    await svc.dispose();
    await waiting;

    // Nothing listens on the port any more.
    await expectLater(
        Socket.connect(InternetAddress.loopbackIPv4, port), throwsException);
  });
}
