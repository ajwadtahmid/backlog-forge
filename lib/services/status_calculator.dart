import '../models/game.dart';
import '../models/game_status.dart';
import '../models/play_style.dart';
import '../services/database/app_database.dart';

enum CompletionThreshold { essential, extended, completionist }

/// Derives a game's computed status from its playtime and time-to-beat data.
///
/// A game's own Play Style, when it has one, decides what counts as finished;
/// [t] (Settings → Playstyle) applies to games without one.
///
/// Completion check always runs first: if the user has logged enough hours the
/// game is marked completed regardless of any manual override. Only below the
/// threshold does the override apply (preserving e.g. a "playing" state the
/// user set manually).
GameStatus calculateStatus(Game g, CompletionThreshold t) {
  final own = g.playStyle;
  final threshold = own == null
      ? t
      : switch (own.toPlayStyle) {
          PlayStyle.essential => CompletionThreshold.essential,
          PlayStyle.extended => CompletionThreshold.extended,
          PlayStyle.completionist => CompletionThreshold.completionist,
        };
  final target = _resolveTarget(g, threshold);

  // Auto-complete takes priority over manual overrides so users can't
  // accidentally keep a game in "backlog" after logging enough hours.
  if (target != null && g.hoursPlayed >= target) {
    return GameStatus.completed;
  }

  // Below threshold: honour the user's manually chosen status.
  if (g.manualOverride) {
    return g.status.toGameStatus;
  }

  return GameStatus.backlog;
}

/// Returns the target hours for the preferred threshold, falling back
/// through the remaining thresholds if the preferred data is missing.
double? _resolveTarget(Game g, CompletionThreshold t) {
  final preferred = switch (t) {
    CompletionThreshold.essential => g.essentialHours,
    CompletionThreshold.extended => g.extendedHours,
    CompletionThreshold.completionist => g.completionistHours,
  };
  // A zero or negative estimate is not a target: it would mark the game
  // finished the moment it is saved.
  double? positive(double? v) => v != null && v > 0 ? v : null;
  return positive(preferred) ??
      positive(g.essentialHours) ??
      positive(g.extendedHours) ??
      positive(g.completionistHours);
}
