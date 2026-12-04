/// App-wide constants. Centralised here so a single change propagates everywhere.
abstract final class AppConstants {
  // ── Import sanity limits ────────────────────────────────────────────────────
  /// Lowest and highest personal rating; anything else in an import is dropped.
  static const kMinRating = 1;
  static const kMaxRating = 10;

  /// Upper bound for imported play time (100,000 hours). Larger or negative
  /// values come from a corrupt or hand-edited file.
  static const kMaxPlaytimeMinutes = 6000000;

  /// Upper bound for imported time-to-beat hours. Zero and negative values are
  /// dropped too: a zero target would mark every game completed.
  static const kMaxHltbHours = 10000.0;

  // ── Network timeouts ────────────────────────────────────────────────────────
  /// Timeout for each request to howlongtobeat.com (made from the device).
  static const kHltbTimeout = Duration(seconds: 15);

  /// Timeout for Steam library requests via the Cloudflare Worker (no cold
  /// starts; the Worker itself gives up on Steam after 15 s).
  static const kSteamTimeout = Duration(seconds: 20);

  // ── Debounce / pacing ───────────────────────────────────────────────────────
  /// Debounce delay before firing a search query while the user is typing.
  static const kSearchDebounce = Duration(milliseconds: 400);

  /// Delay before the Backlog / Completed lists re-filter while typing. Much
  /// shorter than [kSearchDebounce] because it is a local filter, not a request.
  static const kListSearchDebounce = Duration(milliseconds: 150);

  /// Wait for a burst of database writes (a sync) to settle before the Stats
  /// tab recomputes its numbers.
  static const kStatsDebounce = Duration(milliseconds: 300);

  // ── Query limits ────────────────────────────────────────────────────────────
  /// Maximum search query length; mirrors the server-side cap in app.py.
  static const kMaxQueryLength = 100;

  // ── Progress thresholds ─────────────────────────────────────────────────────
  /// Progress ratio below which a started game is considered "barely played".
  static const kBarelyPlayedRatio = 0.10;

  /// Progress ratio at or above which a game is considered "halfway done".
  static const kHalfwayRatio = 0.50;

  // ── UI layout ───────────────────────────────────────────────────────────────
  /// Height of the artwork header on the game detail screen.
  static const kDetailHeaderHeight = 280.0;

  /// Inset from the edges for the title overlay on the artwork header.
  static const kArtworkTitlePadding = 20.0;

  // ── Daily budget stepper ────────────────────────────────────────────────────
  static const kMinBudget = 0.5;
  static const kMaxBudget = 12.0;
  static const kBudgetStep = 0.5;

  // ── HLTB retry window ───────────────────────────────────────────────────────
  /// Games whose HLTB lookup was attempted within this window are skipped on
  /// re-sync, avoiding redundant scrapes for titles not found on HLTB.
  static const kHltbRetryWindow = Duration(days: 7);

  // ── Play Next ───────────────────────────────────────────────────────────────
  /// Number of picks shown on the Play Next tab.
  static const kPickCount = 5;

  /// "Almost Done" needs at least this many hours left. A game with nothing
  /// left to play is finished, and the card shows one decimal, so anything
  /// under 0.1h would read "0.0h left".
  static const kAlmostDoneMinRemainingHours = 0.1;

  /// "Quickest" needs at least this many hours left. HowLongToBeat averages
  /// are rough, so a game within half an hour of its estimate is effectively
  /// done rather than a quick next play.
  static const kQuickestMinRemainingHours = 0.5;

  // ── Progress bar colour bands ───────────────────────────────────────────────
  /// Progress ratio at which the bar transitions from primary → amber.
  static const kProgressColorMidThreshold = 0.33;

  /// Progress ratio at which the bar transitions from amber → green.
  static const kProgressColorHiThreshold = 0.66;

  // ── Game length buckets ─────────────────────────────────────────────────────
  /// Upper bound (exclusive) for the "short" length-filter bucket. UI labels
  /// must match: "Short < 10h", "Medium 10–30h", "Long ≥ 30h".
  static const kShortGameHours = 10.0;

  /// Lower bound for the "long" bucket; upper bound for "medium". UI labels must
  /// stay in sync with [kShortGameHours].
  static const kMediumGameHours = 30.0;

  // ── SQL sort sentinel ───────────────────────────────────────────────────────
  /// Placeholder hours value used in ORDER BY expressions so games without
  /// HLTB data always sort to the end of the list.
  static const kSortNoDataSentinel = 9999.0;

  // ── List scroll clearance ───────────────────────────────────────────────────
  /// Bottom padding when a FAB is visible so the last row is not obscured.
  static const kFabClearance = 80.0;

  /// Bottom padding when the bulk-action bar is visible.
  static const kBulkBarClearance = 72.0;
}
