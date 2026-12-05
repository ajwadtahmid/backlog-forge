import '../services/database/app_database.dart';

/// Stands in for "no completion date" in the year filter. Imported games and
/// older rows can be completed without a date.
const kUndatedYear = 0;

/// The years that have completed games, newest first, with [kUndatedYear]
/// last when any completed game has no date.
List<int> completedYears(List<Game> games) {
  final years = <int>{};
  var undated = false;
  for (final g in games) {
    final at = g.completedAt;
    if (at == null) {
      undated = true;
    } else {
      years.add(at.year);
    }
  }
  return [
    ...years.toList()..sort((a, b) => b.compareTo(a)),
    if (undated) kUndatedYear,
  ];
}

/// The games completed in [year]; all of them when [year] is null.
List<Game> completedIn(List<Game> games, int? year) {
  if (year == null) return games;
  return games
      .where((g) => (g.completedAt?.year ?? kUndatedYear) == year)
      .toList();
}

/// Hours played across [games].
double hoursPlayed(List<Game> games) =>
    games.fold<int>(0, (sum, g) => sum + g.playtimeMinutes) / 60;
