import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../constants.dart';
import '../../providers/play_next_provider.dart';
import '../../providers/stats_provider.dart';
import '../../util/ui_tokens.dart';
import '../../providers/daily_budget_provider.dart';
import '../../services/database/app_database.dart';
import '../../models/game.dart';
import '../../util/date_format.dart';
import '../../util/number_format.dart';
import '../../widgets/pick_card.dart';
import '../../widgets/skeleton_loaders.dart';

/// The snapshot of picks, brought up to date: rows come from the live data,
/// and a game that has since been completed or deleted drops out.
List<Game> _livePicks(List<Game> picks, Map<int, Game>? live) {
  if (live == null) return picks;
  return [
    for (final p in picks)
      if (live[p.id] case final g? when isInBacklog(g)) g,
  ];
}

class PlayNextTab extends ConsumerWidget {
  const PlayNextTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playNextProvider);
    final notifier = ref.read(playNextProvider.notifier);

    final isShuffle = state.method == FindMethod.shuffle;

    // One scroll view for the whole tab: at large text, on a short phone or in
    // landscape the controls alone can fill the screen, and the picks must
    // still be reachable.
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Method selector ───────────────────────────────────────
          IntrinsicHeight(
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MethodCard(
                  icon: Icons.shuffle,
                  title: 'Shuffle',
                  subtitle: 'Weighted random pick from your backlog',
                  selected: state.method == FindMethod.shuffle,
                  onTap: () => notifier.setMethod(FindMethod.shuffle),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MethodCard(
                  icon: Icons.local_fire_department,
                  title: 'Endgame',
                  subtitle: 'Games you\'re almost done with or can finish fastest',
                  selected: state.method == FindMethod.endgame,
                  onTap: () => notifier.setMethod(FindMethod.endgame),
                ),
              ),
            ],
          ),
          ),
          const SizedBox(height: 16),

          // ── Primary action ────────────────────────────────────────
          if (isShuffle)
            _ActionCard(
              icon: state.loading ? Icons.hourglass_empty : Icons.casino_outlined,
              title: state.loading ? 'Finding…' : 'Find Games',
              loading: state.loading,
              onTap: notifier.spin,
            )
          else
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: _EndgameViewCard(
                        icon: Icons.hourglass_bottom,
                        title: 'Almost Done',
                        selected: state.endgameView == EndgameView.almostDone,
                        loading: state.loading,
                        onTap: () => notifier.setEndgameView(EndgameView.almostDone),
                      ),
                    ),
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    Expanded(
                      child: _EndgameViewCard(
                        icon: Icons.bolt,
                        title: 'Quickest',
                        selected: state.endgameView == EndgameView.quickest,
                        loading: state.loading,
                        onTap: () => notifier.setEndgameView(EndgameView.quickest),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // ── Progress filter (Almost Done only) ────────────────────
          if (!isShuffle && state.endgameView == EndgameView.almostDone) ...[
            const SizedBox(height: 12),
            _ProgressThresholdRow(
              threshold: state.almostDoneThreshold,
              onChanged: notifier.updateProgressThreshold,
              onChangeEnd: (_) => notifier.applyProgressThreshold(),
            ),
          ],

          const SizedBox(height: 24),
                  ],
                ),
              ),
              if (state.loading)
                const SliverToBoxAdapter(
                  child: SizedBox(height: 396, child: PlayNextSkeleton()),
                )
              else if (!state.spun)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _PlayNextHint(
                    // The whole backlog, not the filtered Backlog tab list.
                    backlogEmpty:
                        ref.watch(statsProvider).asData?.value.backlogCount ==
                            0,
                  ),
                )
              else
                _PicksSection(
                  picks: _livePicks(
                      state.picks,
                      ref.watch(playNextLiveGamesProvider).asData?.value),
                  method: state.method,
                  endgameView: state.endgameView,
                  lockedIds: state.lockedIds,
                  onToggleLock: notifier.toggleLock,
                  scoreReasons: state.scoreReasons,
                  almostDoneThreshold: state.almostDoneThreshold,
                  endgameDisplayCount: state.endgameDisplayCount,
                  onLoadMore: notifier.loadMoreEndgame,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Shown below the mode cards before the first search, so the tab never looks
/// like a half-loaded screen.
class _PlayNextHint extends StatelessWidget {
  const _PlayNextHint({required this.backlogEmpty});
  final bool backlogEmpty;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              backlogEmpty ? Icons.inbox_outlined : Icons.casino_outlined,
              size: 56,
              color: cs.onSurfaceVariant.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 12),
            Text(
              backlogEmpty
                  ? 'Your backlog is empty.\nAdd some games and suggestions will show up here.'
                  : 'Pick a mode, then tap the button above to get suggestions from your backlog.',
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// A card's title: icon and text on one line, the text allowed to wrap so it
/// is never clipped at large text sizes.
class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.icon, required this.title, required this.color});
  final IconData icon;
  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ],
    );
  }
}

/// Full-width action card used for the Shuffle "Find Games" button.
class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.loading,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      enabled: !loading,
      child: Material(
        color: cs.primary,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: loading ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: _CardTitle(icon: icon, title: title, color: cs.onPrimary),
          ),
        ),
      ),
    );
  }
}

/// Selection card for "Almost Done" / "Quickest" sub-views.
class _EndgameViewCard extends StatelessWidget {
  const _EndgameViewCard({
    required this.icon,
    required this.title,
    required this.selected,
    required this.loading,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool selected;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bgColor = selected ? cs.primary : cs.surfaceContainerHigh;
    final fgColor = selected ? cs.onPrimary : cs.onSurface;

    return Semantics(
      button: true,
      selected: selected,
      enabled: !loading,
      child: Material(
        color: bgColor,
        animationDuration: kAnimNormal,
        child: InkWell(
          onTap: loading ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: _CardTitle(icon: icon, title: title, color: fgColor),
          ),
        ),
      ),
    );
  }
}

/// Compact single-row slider for the "Almost Done" completion threshold.
class _ProgressThresholdRow extends StatelessWidget {
  const _ProgressThresholdRow({
    required this.threshold,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double threshold;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final pct = (threshold * 100).round();

    return Row(
      children: [
        Icon(Icons.tune_rounded, size: 15, color: cs.onSurfaceVariant),
        const SizedBox(width: 6),
        Text(
          'Min. progress',
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(width: 4),
        Text(
          '$pct%',
          style: tt.bodySmall?.copyWith(
            color: cs.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        Expanded(
          child: Slider(
            value: threshold,
            min: 0.50,
            max: 0.95,
            divisions: 9,
            label: '$pct%',
            semanticFormatterCallback: (v) => '${(v * 100).round()} percent',
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
      ],
    );
  }
}

/// Top-level method selector card — shows title + subtitle so users
/// understand what each mode does before selecting it.
class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final bgColor = selected ? cs.primary : cs.surfaceContainerHigh;
    final fgColor = selected ? cs.onPrimary : cs.onSurface;
    final subColor = selected
        ? cs.onPrimary.withValues(alpha: 0.75)
        : cs.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: bgColor,
        animationDuration: kAnimNormal,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: selected ? BorderSide.none : BorderSide(color: cs.outlineVariant),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _CardTitle(icon: icon, title: title, color: fgColor),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: tt.bodySmall?.copyWith(color: subColor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The picks, as slivers inside the tab's scroll view.
class _PicksSection extends ConsumerWidget {
  const _PicksSection({
    required this.picks,
    required this.method,
    required this.endgameView,
    required this.lockedIds,
    required this.onToggleLock,
    required this.scoreReasons,
    required this.almostDoneThreshold,
    required this.endgameDisplayCount,
    required this.onLoadMore,
  });

  final List<Game> picks;
  final FindMethod method;
  final EndgameView endgameView;
  final Set<int> lockedIds;
  final void Function(int) onToggleLock;
  final Map<int, String> scoreReasons;
  final double almostDoneThreshold;
  final int endgameDisplayCount;
  final VoidCallback onLoadMore;

  String _subtitle(Game game) {
    switch (method) {
      case FindMethod.shuffle:
        final lp = game.lastPlayedAt;
        final String playedPart;
        if (lp == null) {
          // Fallback: if playtimeMinutes > 0 but lastPlayedAt is null (manually added/edited),
          // don't say "Never played"
          if (game.playtimeMinutes > 0) {
            playedPart = '';
          } else {
            playedPart = 'Never played';
          }
        } else {
          final days = DateTime.now().difference(lp).inDays;
          if (days == 0) {
            playedPart = 'Played today';
          } else if (days == 1) {
            playedPart = 'Played yesterday';
          } else {
            playedPart = 'Not played in $days days';
          }
        }
        final target = game.displayTargetHours;
        if (target == null || target <= 0) return playedPart.isEmpty ? 'No playtime data' : playedPart;
        final played = game.hoursPlayed;
        if (played <= 0) {
          return '${playedPart.isEmpty ? 'Never played' : playedPart}  |  ~${formatHours(target)} to beat';
        }
        final pct = ((played / target) * 100).clamp(0.0, 100.0);
        final rem = (target - played).clamp(0.0, double.infinity);
        final progressStr = '${pct.toStringAsFixed(0)}% completed  |  ~${formatHours(rem)} left';
        return playedPart.isEmpty ? progressStr : '$playedPart  |  $progressStr';

      case FindMethod.endgame:
        switch (endgameView) {
          case EndgameView.almostDone:
            final target = game.displayTargetHours;
            if (target == null || target <= 0) return '';
            final played = game.hoursPlayed;
            final pct = ((played / target) * 100).clamp(0.0, 100.0);
            final rem = (target - played).clamp(0.0, double.infinity);
            return '${pct.toStringAsFixed(0)}% completed  |  ~${formatHours(rem)} left';

          case EndgameView.quickest:
            final target = game.displayTargetHours;
            if (target == null) return 'Unknown length';
            final remaining = (target - game.hoursPlayed)
                .clamp(0.0, double.infinity);
            return '~${formatHours(remaining)} left';
        }
    }
  }

  String? _estimatedDoneBy(Game game, double budget) {
    final target = game.displayTargetHours;
    if (target == null) return null;
    return estimatedDoneByLabel(target - game.hoursPlayed, budget);
  }

  void _showReason(BuildContext context, Game game, String reason) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Why "${game.name}"?'),
        content: Text(reason),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budget = ref.watch(dailyBudgetProvider).asData?.value ?? 0.0;
    if (picks.isEmpty) {
      final thresholdPct = (almostDoneThreshold * 100).round();
      final message = switch ((method, endgameView)) {
        (FindMethod.endgame, EndgameView.almostDone) =>
          'No games are ≥$thresholdPct% complete. Try lowering the threshold above.',
        (FindMethod.endgame, EndgameView.quickest) =>
          'No backlog games have time-to-beat data yet. Try syncing first.',
        _ => 'Your backlog is empty.',
      };
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off, size: 48, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text(
                message,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final isShuffle = method == FindMethod.shuffle;
    final displayPicks = isShuffle
        ? picks
        : picks.take(endgameDisplayCount).toList();
    final hasMore = !isShuffle && picks.length > endgameDisplayCount;
    final remaining = picks.length - endgameDisplayCount;

    final countMsg = isShuffle && picks.length < AppConstants.kPickCount
        ? 'Only ${picks.length} game${picks.length == 1 ? '' : 's'} matched.'
        : null;

    return SliverMainAxisGroup(
      slivers: [
        if (countMsg != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                countMsg,
                style: TextStyle(color: Theme.of(context).colorScheme.tertiary),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        SliverList.separated(
          itemCount: displayPicks.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final game = displayPicks[i];
            final reason = scoreReasons[game.id];
            return PickCard(
              game: game,
              subtitle: _subtitle(game),
              estimatedDoneBy: _estimatedDoneBy(game, budget),
              locked: isShuffle && lockedIds.contains(game.id),
              onToggleLock: isShuffle ? () => onToggleLock(game.id) : null,
              onShowReason: (isShuffle && reason != null)
                  ? () => _showReason(context, game, reason)
                  : null,
            );
          },
        ),
        if (hasMore)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: OutlinedButton.icon(
                onPressed: onLoadMore,
                icon: const Icon(Icons.expand_more, size: 18),
                label: Text(
                  'Load ${remaining.clamp(1, AppConstants.kPickCount)} more'
                  '  ·  $remaining remaining',
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 44),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
