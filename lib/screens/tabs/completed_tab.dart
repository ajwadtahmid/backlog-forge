import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/game_status.dart';
import '../../providers/sort_provider.dart';
import '../../providers/game_actions_provider.dart';
import '../../services/database/app_database.dart';
import '../../services/database/games_dao.dart';
import '../../util/completed_years.dart';
import '../../util/number_format.dart';
import 'game_list_tab_shared.dart';

const _kCompletedSortModes = [
  (SortMode.alphabetical, 'A–Z'),
  (SortMode.progress, 'Progress'),
  (SortMode.shortest, 'Shortest'),
  (SortMode.longest, 'Longest'),
  (SortMode.highestRated, 'Rated'),
];

class CompletedTab extends ConsumerStatefulWidget {
  const CompletedTab({super.key});

  @override
  ConsumerState<CompletedTab> createState() => _CompletedTabState();
}

class _CompletedTabState extends ConsumerState<CompletedTab>
    with GameListTabMixin<CompletedTab> {

  Future<void> _bulkMoveToBacklog(List<Game> filtered) async {
    final selected =
        filtered.where((g) => selectedIds.contains(g.id)).toList();
    if (!await confirmBulk(selected.length, 'Move {n} to the backlog?', confirmLabel: 'Move to backlog')) return;
    await ref.read(gameActionsProvider).bulkMoveToBacklog(selected);
    if (mounted) {
      cancelSelection();
      showSnack('${selected.length} game${selected.length == 1 ? '' : 's'} moved to backlog');
    }
  }

  Future<void> _bulkMarkPlaying(List<Game> filtered) async {
    final selected =
        filtered.where((g) => selectedIds.contains(g.id)).toList();
    if (!await confirmBulk(selected.length, 'Mark {n} as playing?', confirmLabel: 'Mark playing')) return;
    await ref
        .read(gameActionsProvider)
        .bulkMarkPlaying(selected, preserveCompletedAt: true);
    if (mounted) {
      cancelSelection();
      showSnack('${selected.length} game${selected.length == 1 ? '' : 's'} marked as playing');
    }
  }

  Future<void> _bulkStopReplaying(List<Game> filtered) async {
    final selected = filtered
        .where((g) => selectedIds.contains(g.id) && g.status == GameStatus.playing.name)
        .toList();
    if (selected.isEmpty) {
      showSnack('No playing games selected');
      return;
    }
    if (!await confirmBulk(selected.length, 'Stop replaying {n}?', confirmLabel: 'Stop replaying')) return;
    await ref.read(gameActionsProvider).bulkStopReplaying(selected);
    if (mounted) {
      cancelSelection();
      showSnack('${selected.length} game${selected.length == 1 ? '' : 's'} removed from playing');
    }
  }

  Widget _buildSortChips(SortMode current) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: _kCompletedSortModes.map((e) {
          final (mode, label) = e;
          return ChoiceChip(
            label: Text(label),
            selected: current == mode,
            showCheckmark: false,
            onSelected: (_) => ref
                .read(completedSortModeProvider.notifier)
                .set(mode),
            visualDensity: VisualDensity.compact,
          );
        }).toList(),
      ),
    );
  }

  Widget _buildExtraFilterChips(ExtraFilter current) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          _extraChip('Has rating', ExtraFilter.rated, current),
          _extraChip('Has notes', ExtraFilter.withNotes, current),
        ],
      ),
    );
  }

  Widget _buildYearChips(List<int> years, int? current) {
    if (years.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          ChoiceChip(
            label: const Text('All'),
            selected: current == null,
            showCheckmark: false,
            onSelected: (_) =>
                ref.read(completedYearProvider.notifier).set(null),
            visualDensity: VisualDensity.compact,
          ),
          for (final y in years)
            ChoiceChip(
              label: Text(y == kUndatedYear ? 'No date' : '$y'),
              selected: current == y,
              showCheckmark: false,
              onSelected: (_) =>
                  ref.read(completedYearProvider.notifier).set(y),
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }

  /// "2026 · 14 games · 312 h played" for the chosen year.
  Widget _buildYearSummary(int year, List<Game> inYear) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final hours = formatCount(hoursPlayed(inYear).round());
    final label = year == kUndatedYear ? 'No completion date' : '$year';
    final n = inYear.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(
        '$label · $n ${n == 1 ? 'game' : 'games'} · $hours h played',
        style: tt.bodyMedium?.copyWith(
            color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _extraChip(String label, ExtraFilter f, ExtraFilter current) {
    final selected = current == f;
    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => ref
          .read(completedExtraFilterProvider.notifier)
          .set(selected ? ExtraFilter.any : f),
      visualDensity: VisualDensity.compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sortMode = ref.watch(completedSortModeProvider);
    final extraFilter = ref.watch(completedExtraFilterProvider);
    final allCompleted = ref.watch(completedSortedProvider);

    final years = completedYears(allCompleted.asData?.value ?? const []);
    // A year with no games left (after a clear, say) falls back to all years.
    final chosen = ref.watch(completedYearProvider);
    final year = years.contains(chosen) ? chosen : null;
    final gamesFuture = allCompleted.whenData((l) => completedIn(l, year));

    final activeFilters =
        (extraFilter != ExtraFilter.any ? 1 : 0) + (year != null ? 1 : 0);

    return buildGameListBody(
      gamesFuture: gamesFuture,
      activeFilters: activeFilters,
      onRetry: () => ref.invalidate(completedSortedProvider),
      onClearFilters: () {
        ref.read(completedExtraFilterProvider.notifier).set(ExtraFilter.any);
        ref.read(completedYearProvider.notifier).set(null);
      },
      searchHint: 'Search completed…',
      emptyText: 'No games completed yet',
      emptyIcon: Icons.emoji_events_outlined,
      isInCompletedTab: true,
      extraControls: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (year != null)
            _buildYearSummary(year, gamesFuture.asData?.value ?? const []),
          ExpansionTile(
            initiallyExpanded: false,
            title: Text(
                activeFilters > 0 ? 'Sort & Filter ($activeFilters on)' : 'Sort & Filter',
                style: Theme.of(context).textTheme.bodyMedium),
            tilePadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
            childrenPadding: EdgeInsets.zero,
            children: [
              const FilterGroupHeading('Sort by'),
              _buildSortChips(sortMode),
              if (years.isNotEmpty) ...[
                const FilterGroupHeading('Completed in'),
                _buildYearChips(years, year),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Text(
                    'A completion date is when the game was marked completed. '
                    'For games the app completed on its own, that is when it '
                    'noticed.',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
              const FilterGroupHeading('Show only'),
              _buildExtraFilterChips(extraFilter),
            ],
          ),
        ],
      ),
      bulkActionBar: (filtered) => BulkActionBar(
        selectedCount: selectedIds.length,
        onCancel: cancelSelection,
        actions: [
          BulkAction(
            icon: Icons.inbox_outlined,
            label: 'Move to backlog',
            shortLabel: 'Backlog',
            onPressed: () => guarded(() => _bulkMoveToBacklog(filtered)),
          ),
          BulkAction(
            icon: Icons.replay_outlined,
            label: 'Mark playing',
            shortLabel: 'Replaying',
            onPressed: () => guarded(() => _bulkMarkPlaying(filtered)),
          ),
          BulkAction(
            icon: Icons.stop_circle_outlined,
            label: 'Stop replaying',
            shortLabel: 'Stop',
            onPressed: () => guarded(() => _bulkStopReplaying(filtered)),
          ),
        ],
      ),
    );
  }
}
