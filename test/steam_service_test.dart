import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/providers/library_provider.dart';
import 'package:backlogforge/services/api_config.dart';
import 'package:backlogforge/services/steam_service.dart';
import 'package:backlogforge/services/sync_exception.dart';


const _steamId = '76561190000000001';


void main() {
  group('Steam library parsing', () {
    Future<T> withBody<T>(String body, Future<T> Function() run,
        {int status = 200}) {
      return http.runWithClient(
          run, () => MockClient((_) async => http.Response(body, status)));
    }

    test('reads a normal library', () async {
      final games = await withBody(
          jsonEncode([
            {'appid': 10, 'name': 'A', 'playtime_forever': 5}
          ]),
          () => SteamService().getOwnedGames(_steamId));
      expect(games.single.appId, 10);
    });

    test('a malformed entry is a Steam error, not a crash', () async {
      for (final body in [
        jsonEncode([
          {'appid': 'ten', 'name': 'A'}
        ]),
        jsonEncode([
          {'name': 'no id'}
        ]),
        jsonEncode(['not a map']),
      ]) {
        await expectLater(
            withBody(body, () => SteamService().getOwnedGames(_steamId)),
            throwsA(isA<SteamApiException>()),
            reason: body);
      }
    });

    test('a dropped connection is reported as a network error', () async {
      await expectLater(
          http.runWithClient(() => SteamService().getOwnedGames(_steamId),
              () => MockClient((_) async => throw http.ClientException('x'))),
          throwsA(isA<NetworkException>()));
    });

    test('single-game lookup treats a malformed entry the same way', () async {
      await expectLater(
          withBody(
              jsonEncode([
                {'appid': 1}
              ]),
              () => SteamService().getGamePlaytime(_steamId, 1)),
          throwsA(isA<SteamApiException>()));
    });
  });

  group('backend errors', () {
    Future<Object> failWith(int status) async {
      try {
        await http.runWithClient(
            () => SteamService().getOwnedGames(_steamId),
            () => MockClient(
                (_) async => http.Response('{"error":"x"}', status)));
      } catch (e) {
        return e;
      }
      throw StateError('expected a failure');
    }

    test('429 asks the user to wait; 401 asks them to update', () async {
      final limited = await failWith(429);
      expect(limited, isA<SteamApiException>());
      expect(syncErrorMessage(limited), contains('wait a minute'));
      expect(syncErrorMessage(await failWith(401)), contains('update the app'));
    });

    test('other failures keep the generic message', () async {
      expect(syncErrorMessage(await failWith(502)), contains('Could not reach Steam'));
    });

    test('403 is still a private profile', () async {
      expect(await failWith(403), isA<ProfilePrivateException>());
    });
  });

  test('a trailing slash on the backend URL is dropped', () {
    expect(ApiConfig.withoutTrailingSlash('https://h.example/'), 'https://h.example');
    expect(ApiConfig.withoutTrailingSlash('https://h.example'), 'https://h.example');
    expect(ApiConfig.withoutTrailingSlash('https://h.example//'), 'https://h.example');
  });
}
