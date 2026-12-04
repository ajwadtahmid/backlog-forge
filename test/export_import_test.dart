import 'dart:convert';
import 'package:drift/drift.dart' show Value;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/services/database/app_database.dart';
import 'package:backlogforge/services/export_import_service.dart';
import 'package:backlogforge/models/game_status.dart';

String _makeJson({
  String? status,
  String? playStyle,
  String? completedAt,
}) =>
    '''
{
  "version": 1,
  "exportedAt": "2026-01-01T00:00:00.000Z",
  "steamId": "12345678901234567",
  "games": [
    {
      "appId": 1234,
      "name": "Test Game",
      "playtimeMinutes": 120,
      "status": ${status != null ? '"$status"' : 'null'},
      "essentialHours": 10.5,
      "extendedHours": null,
      "completionistHours": null,
      "hltbName": "Test Game",
      "hltbImageUrl": null,
      "playStyle": ${playStyle != null ? '"$playStyle"' : 'null'},
      "manualOverride": false,
      "addedAt": "2025-01-01T00:00:00.000Z",
      "completedAt": ${completedAt != null ? '"$completedAt"' : 'null'},
      "lastPlayedAt": null
    }
  ]
}
''';

void main() {
  exportTests();
  group('ExportImportService.parseImportJson', () {
    test('parses valid game fields correctly', () {
      final companions = ExportImportService.parseImportJson(
        _makeJson(status: 'completed', completedAt: '2025-06-01T00:00:00.000Z'),
      );
      expect(companions.length, 1);
      final g = companions.first;
      expect(g.appId.value, 1234);
      expect(g.name.value, 'Test Game');
      expect(g.playtimeMinutes.value, 120);
      expect(g.status.value, 'completed');
      expect(g.essentialHours.value, 10.5);
      expect(g.completedAt.value, DateTime.utc(2025, 6, 1));
    });

    test('unknown status defaults to backlog', () {
      final companions = ExportImportService.parseImportJson(
        _makeJson(status: 'invalid_status'),
      );
      expect(companions.first.status.value, GameStatus.backlog.name);
    });

    test('null status defaults to backlog', () {
      final companions = ExportImportService.parseImportJson(
        _makeJson(status: null),
      );
      expect(companions.first.status.value, GameStatus.backlog.name);
    });

    test('valid statuses are preserved', () {
      for (final s in ['backlog', 'playing', 'completed']) {
        final companions = ExportImportService.parseImportJson(
          _makeJson(status: s),
        );
        expect(companions.first.status.value, s);
      }
    });

    test('unknown playStyle maps to null', () {
      final companions = ExportImportService.parseImportJson(
        _makeJson(status: 'backlog', playStyle: 'bogus'),
      );
      expect(companions.first.playStyle.value, isNull);
    });

    test('valid playStyles are preserved', () {
      for (final ps in ['essential', 'extended', 'completionist']) {
        final companions = ExportImportService.parseImportJson(
          _makeJson(status: 'backlog', playStyle: ps),
        );
        expect(companions.first.playStyle.value, ps);
      }
    });

    test('null completedAt parses to null', () {
      final companions = ExportImportService.parseImportJson(
        _makeJson(status: 'backlog', completedAt: null),
      );
      expect(companions.first.completedAt.value, isNull);
    });

    test('throws FormatException on unsupported version', () {
      final json = _makeJson(status: 'backlog').replaceFirst(
        '"version": 1',
        '"version": 99',
      );
      expect(
        () => ExportImportService.parseImportJson(json),
        throwsA(isA<FormatException>()),
      );
    });

    test('round-trip: export JSON parses back to equivalent companions', () {
      // Build a known JSON payload and verify all key fields survive the round-trip.
      const json = '''
{
  "version": 1,
  "exportedAt": "2026-01-01T00:00:00.000Z",
  "steamId": "12345678901234567",
  "games": [
    {
      "appId": 42,
      "name": "Portal 2",
      "playtimeMinutes": 300,
      "status": "completed",
      "essentialHours": 8.5,
      "extendedHours": 12.0,
      "completionistHours": 20.0,
      "hltbName": "Portal 2",
      "hltbImageUrl": "https://example.com/img.jpg",
      "playStyle": "extended",
      "manualOverride": true,
      "addedAt": "2024-03-15T10:00:00.000Z",
      "completedAt": "2024-04-01T08:00:00.000Z",
      "lastPlayedAt": "2024-04-01T08:00:00.000Z"
    }
  ]
}
''';
      final companions = ExportImportService.parseImportJson(json);
      expect(companions.length, 1);
      final g = companions.first;
      expect(g.appId.value, 42);
      expect(g.name.value, 'Portal 2');
      expect(g.playtimeMinutes.value, 300);
      expect(g.status.value, 'completed');
      expect(g.essentialHours.value, 8.5);
      expect(g.extendedHours.value, 12.0);
      expect(g.completionistHours.value, 20.0);
      expect(g.playStyle.value, 'extended');
      expect(g.manualOverride.value, isTrue);
      expect(g.completedAt.value, DateTime.utc(2024, 4, 1, 8));
    });
  });
}

// ── Exports ──────────────────────────────────────────────────────────────────

Game _exportGame({
  String name = 'Game',
  String? notes,
  int? rating,
  String? hltbName,
  int minutes = 90,
}) =>
    Game(
      id: 1,
      steamId: 's',
      appId: 10,
      name: name,
      playtimeMinutes: minutes,
      essentialHours: 12.34,
      extendedHours: null,
      completionistHours: 80,
      status: 'backlog',
      addedAt: DateTime(2026, 1, 2),
      manualOverride: false,
      hltbName: hltbName,
      notes: notes,
      rating: rating,
      hltbVerified: false,
    );

void exportTests() {
  group('CSV export', () {
    test('has a header and one row per game', () {
      final csv = ExportImportService.buildExportCsv(
          's', [_exportGame(name: 'A'), _exportGame(name: 'B')]);
      final lines = csv.trim().split('\n');
      expect(lines, hasLength(3));
      expect(lines.first, startsWith('Name,Status,Playtime (h)'));
    });

    test('formats hours and leaves missing values empty', () {
      final row = ExportImportService.buildExportCsv('s', [_exportGame()])
          .trim()
          .split('\n')
          .last;
      expect(row, startsWith('Game,backlog,1.50,,'));
      expect(row, contains('12.3,,80.0'));
    });

    test('quotes commas, quotes and line breaks in names and notes', () {
      final csv = ExportImportService.buildExportCsv('s', [
        _exportGame(name: 'Hades, the "game"', notes: 'line1\nline2'),
      ]);
      expect(csv, contains('"Hades, the ""game"""'));
      expect(csv, contains('"line1\nline2"'));
    });
  });

  group('JSON export', () {
    test('carries notes, rating and the backup owner', () {
      final json = ExportImportService.buildExportJson(
          's', [_exportGame(notes: 'n', rating: 8)]);
      final data = jsonDecode(json) as Map<String, dynamic>;
      expect(data['version'], 1);
      expect(data['steamId'], 's');
      final g = (data['games'] as List).single as Map<String, dynamic>;
      expect(g['notes'], 'n');
      expect(g['rating'], 8);
      expect(g['completedAt'], isNull);
    });

    test('readBackupSteamId reads the owner and shrugs off bad input', () {
      expect(ExportImportService.readBackupSteamId('{"steamId":"abc"}'), 'abc');
      expect(ExportImportService.readBackupSteamId('{"games":[]}'), isNull);
      expect(ExportImportService.readBackupSteamId('not json'), isNull);
      expect(ExportImportService.readBackupSteamId('[1,2]'), isNull);
    });

    test('file names carry the date and the right extension', () {
      expect(ExportImportService.buildFilename(),
          matches(RegExp(r'^backlogforge_export_\d{8}\.json$')));
      expect(ExportImportService.buildCsvFilename(),
          matches(RegExp(r'^backlogforge_export_\d{8}\.csv$')));
    });

    test('parseImportJson keeps non-ASCII names from UTF-8 bytes', () {
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode({
        'version': 1,
        'games': [
          {'appId': 1, 'name': 'Pokémon 日本語', 'addedAt': '2026-01-01T00:00:00.000'}
        ],
      })));
      expect(ExportImportService.parseImportJson(utf8.decode(bytes)).single.name.value,
          'Pokémon 日本語');
    });
  });

  group('export safety', () {
    test('a cell that would run as a spreadsheet formula is made plain text',
        () {
      final csv = ExportImportService.buildExportCsv('s', [
        _exportGame(name: '=HYPERLINK("x")', notes: '-1+1'),
        _exportGame(name: '@SUM(A1)', notes: '+cmd'),
      ]);
      expect(csv, contains('"\'=HYPERLINK(""x"")"'));
      expect(csv, contains("'-1+1"));
      expect(csv, contains("'@SUM(A1)"));
      expect(csv, contains("'+cmd"));
    });

    test('dates are written in UTC so another time zone reads the same moment',
        () {
      final g = _exportGame().copyWith(completedAt: Value(DateTime(2026, 3, 4, 5)));
      final data = jsonDecode(ExportImportService.buildExportJson('s', [g]))
          as Map<String, dynamic>;
      final out = (data['games'] as List).single as Map<String, dynamic>;
      for (final key in ['addedAt', 'completedAt']) {
        expect(out[key], endsWith('Z'), reason: key);
      }
      expect(
          DateTime.parse(out['completedAt'] as String)
              .isAtSameMomentAs(DateTime(2026, 3, 4, 5)),
          isTrue);
    });
  });
}
