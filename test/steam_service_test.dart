import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
