import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/services/steam_auth_service.dart';


const _steamId = '76561190000000001';


void main() {
  group('Steam sign-in response', () {
    Uri response(String returnTo) => Uri.parse('backlogforge://auth').replace(
          queryParameters: {
            'openid.claimed_id':
                'https://steamcommunity.com/openid/id/$_steamId',
            'openid.return_to': returnTo,
          },
        );

    test('is refused when return_to is not this app\'s own callback',
        () async {
      final svc = SteamAuthService();
      svc.buildBackendLoginUrl('https://api.example.com/');
      expect(
          await svc.extractAndVerifySteamId(
              response('https://evil.example.net/auth/steam/callback')),
          isNull);
    });

    test('is refused when no login was started by this instance', () async {
      expect(
          await SteamAuthService().extractAndVerifySteamId(
              response('https://api.example.com/auth/steam/callback')),
          isNull);
    });

    test('the login URL and the accepted return_to are the same value', () {
      final svc = SteamAuthService();
      final url = svc.buildBackendLoginUrl('https://api.example.com/');
      expect(url.queryParameters['openid.return_to'],
          'https://api.example.com/auth/steam/callback');
    });
  });

  test('backup rules keep the secure-storage files out of Auto Backup', () {
    const files = [
      'FlutterSecureStorage.xml',
      'FlutterSecureKeyStorage.xml',
      'FlutterSecureStorageConfiguration:FlutterSecureStorage.xml',
    ];
    for (final rules in ['backup_rules.xml', 'data_extraction_rules.xml']) {
      final xml =
          File('android/app/src/main/res/xml/$rules').readAsStringSync();
      for (final f in files) {
        expect(xml, contains('path="$f"'), reason: '$rules lacks $f');
      }
    }
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('@xml/backup_rules'));
    expect(manifest, contains('@xml/data_extraction_rules'));
  });
}
