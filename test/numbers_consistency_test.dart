import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/models/play_style.dart';
import 'package:backlogforge/models/game.dart';
import 'package:backlogforge/models/game_status.dart';
import 'package:backlogforge/services/database/app_database.dart';
import 'package:backlogforge/services/status_calculator.dart';
import 'package:backlogforge/util/date_format.dart';
import 'package:backlogforge/util/number_format.dart';

Game _game({
  int minutes = 0,
  double? essential,
  double? extended,
  double? completionist,
  String? playStyle,
}) =>
    Game(
      id: 1,
      steamId: 's',
      appId: 1,
      name: 'G',
      playtimeMinutes: minutes,
      essentialHours: essential,
      extendedHours: extended,
      completionistHours: completionist,
      status: 'backlog',
      addedAt: DateTime(2026),
      manualOverride: false,
      hltbVerified: false,
      playStyle: playStyle,
    );

void main() {
  group('a game\'s own Play Style decides when it is finished', () {
    test('without one, the global Playstyle applies', () {
      final g = _game(minutes: 600, essential: 8, extended: 20);
      expect(calculateStatus(g, PlayStyle.essential),
          GameStatus.completed);
      expect(calculateStatus(g, PlayStyle.extended),
          GameStatus.backlog);
    });

    test('with one, it overrides the global Playstyle', () {
      final g = _game(
          minutes: 600, essential: 8, extended: 20, playStyle: 'extended');
      expect(calculateStatus(g, PlayStyle.essential),
          GameStatus.backlog);
      final short = _game(
          minutes: 600, essential: 8, extended: 9, playStyle: 'essential');
      expect(calculateStatus(short, PlayStyle.completionist),
          GameStatus.completed);
    });
  });

  group('target hours', () {
    test('the same rule is used for a game with only Extended data', () {
      final g = _game(extended: 12, playStyle: 'essential');
      expect(g.displayTargetHours, 12);
    });

    test('hoursPlayed converts the stored minutes', () {
      expect(_game(minutes: 90).hoursPlayed, 1.5);
    });
  });

  group('finish date', () {
    final now = DateTime(2026, 12, 20, 15);

    test('counts calendar days and rolls into the next year', () {
      expect(doneByDate(10, 2, now: now), 'Dec 25');
      expect(doneByDate(60, 2, now: now), 'Jan 19, 2027');
    });

    test('is null with nothing left or no budget', () {
      expect(doneByDate(0, 2, now: now), isNull);
      expect(doneByDate(5, 0, now: now), isNull);
    });

    test('the label and the plain date agree', () {
      expect(estimatedDoneByLabel(10, 2, now: now), 'Est. done by Dec 25');
    });
  });

  group('number text', () {
    test('hours under one hour are minutes', () {
      expect(formatHours(0.75), '45m');
      expect(formatHours(3.24), '3.2h');
    });

    test('large counts get thousands separators', () {
      expect(formatCount(48214), '48,214');
      expect(formatCount(999), '999');
      expect(formatCount(1388.4), '1,388');
    });
  });
}
