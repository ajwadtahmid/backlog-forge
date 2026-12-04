import '../services/app_logger.dart';
import '../services/sync_exception.dart';
import '../providers/library_provider.dart' show syncErrorMessage;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../constants.dart';
import '../models/game.dart';
import '../util/date_format.dart';
import '../models/game_status.dart';
import '../models/play_style.dart';
import '../providers/game_actions_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/daily_budget_provider.dart';
import '../services/database/app_database.dart';
import '../services/steam_service.dart';
import '../theme.dart';
import '../util/platform.dart';
import '../util/ui_tokens.dart';
import '../widgets/artwork_image.dart';
import '../widgets/dialogs/game_detail_dialogs.dart';
import '../widgets/game_detail_widgets.dart';

/// Full-screen detail view for a single game.
/// Watches [gameDetailProvider] so all edits are reflected immediately.
class GameDetailScreen extends ConsumerStatefulWidget {
  final Game game;
  const GameDetailScreen({super.key, required this.game});

  @override
  ConsumerState<GameDetailScreen> createState() => _GameDetailScreenState();
}

class _GameDetailScreenState extends ConsumerState<GameDetailScreen> {
  bool _saving = false;

  /// Rating shown while the slider is being dragged. The value is written once,
  /// when the finger lifts, rather than on every notch.
  double? _draftRating;

  /// True once the artwork header has scrolled up under the toolbar. The
  /// toolbar is see-through over the artwork, but must turn opaque (and name
  /// the game) when content scrolls beneath it, or the back button sits on
  /// top of the section labels.
  final _scroll = ScrollController();
  bool _toolbarSolid = false;

  void _onScroll() {
    final solid = _scroll.hasClients &&
        _scroll.offset >
            AppConstants.kDetailHeaderHeight -
                kToolbarHeight -
                MediaQuery.paddingOf(context).top;
    if (solid != _toolbarSolid) setState(() => _toolbarSolid = solid);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _withSaving(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  // Status and play style are read straight from the watched game, so a change
  // made elsewhere (a sync, a bulk action) shows up here instead of leaving
  // stale selections.
  double? _targetHours(Game game) => game.displayTargetHours;

  Future<void> _setStatus(Game game, GameStatus next) async {
    if (next == game.status.toGameStatus) return;
    await _withSaving(
      () => ref
          .read(gameActionsProvider)
          .setStatus(
            game,
            next,
            preserveCompletedAt:
                next == GameStatus.playing && game.completedAt != null,
          ),
    );
  }

  Future<void> _setPlayStyle(Game game, PlayStyle style) async {
    if (style == game.playStyle.toPlayStyle) return;
    await _withSaving(
      () => ref.read(gameActionsProvider).setPlayStyle(game, style),
    );
  }

  Future<void> _commitRating(Game game, double value) async {
    final rating = value == 0 ? null : value.toInt();
    try {
      await ref.read(gameActionsProvider).setRating(game, rating);
    } catch (e, st) {
      AppLogger.instance.error('Failed to save rating', e, st);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the rating.')),
        );
      }
    } finally {
      if (mounted) setState(() => _draftRating = null);
    }
  }

  Future<void> _showPlaytimeDialog(BuildContext context, Game game) async {
    final hours = await showDialog<double>(
      context: context,
      builder: (ctx) => PlaytimeDialog(
        initialHours: game.playtimeMinutes / 60.0,
        isSteamGame: game.appId > 0,
      ),
    );
    if (hours != null && mounted) {
      await _withSaving(
        () => ref.read(gameActionsProvider).setPlaytime(game, hours),
      );
    }
  }

  Future<void> _showHltbDialog(BuildContext context, Game game) async {
    final result = await showDialog<HltbDialogResult>(
      context: context,
      builder: (ctx) => HltbDialog(
        essential: game.essentialHours,
        extended: game.extendedHours,
        completionist: game.completionistHours,
      ),
    );
    // Saving without a change must not mark the game as hand-edited, which
    // would stop later HowLongToBeat refreshes from updating it.
    final unchanged = result != null &&
        result.essential == game.essentialHours &&
        result.extended == game.extendedHours &&
        result.completionist == game.completionistHours;
    if (result != null && !unchanged && mounted) {
      await _withSaving(
        () => ref
            .read(gameActionsProvider)
            .setHltbHours(
              game,
              essential: result.essential,
              extended: result.extended,
              completionist: result.completionist,
            ),
      );
    }
  }

  static String _finishByLabel(
    double target,
    double hoursPlayed,
    double budgetPerDay,
  ) {
    final label = doneByDate(target - hoursPlayed, budgetPerDay);
    if (label == null) return '';
    return 'If you play only this at ~${budgetPerDay.toStringAsFixed(1)}h/day: done around $label';
  }

  Future<void> _showNotesDialog(BuildContext context, Game game) async {
    final saved = await showNotesDialog(context, game.notes);
    if (saved != null && mounted) {
      await _withSaving(
        () => ref.read(gameActionsProvider).setNotes(game, saved),
      );
    }
  }

  /// Whether playtime can be pulled from Steam: only for a Steam game and only
  /// when signed in with a real Steam account. A guest has no Steam ID, so the
  /// request could only fail ("Failed to sync playtime from Steam").
  bool _canSyncPlaytime(Game game) {
    final steamId = ref.watch(authProvider).asData?.value.steamId;
    return game.appId > 0 &&
        steamId != null &&
        steamId != AuthNotifier.guestSteamId;
  }

  Future<void> _syncPlaytimeFromSteam(Game game) async {
    if (_saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final auth = await ref.read(authProvider.future);
      final steamId = auth.steamId;
      if (steamId == null ||
          steamId == AuthNotifier.guestSteamId ||
          game.appId <= 0) {
        return;
      }

      final playtimeMinutes = await SteamService().getGamePlaytime(
        steamId,
        game.appId,
      );

      if (playtimeMinutes != null && mounted) {
        await ref
            .read(gameActionsProvider)
            .setPlaytime(game, playtimeMinutes / 60.0);
        messenger.showSnackBar(
          const SnackBar(content: Text('Playtime synced from Steam')),
        );
      } else if (playtimeMinutes == null && mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Steam has no playtime for this game')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(e is SyncException
                ? syncErrorMessage(e)
                : 'Failed to sync playtime from Steam'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Use the live stream from the DB; fall back to the passed game while loading.
    final gameAsync = ref.watch(gameDetailProvider(widget.game.id));
    final game = gameAsync.asData?.value ?? widget.game;
    final dailyBudget = ref.watch(dailyBudgetProvider).asData?.value ?? 0.0;

    final hoursPlayed = game.hoursPlayed;
    final target = _targetHours(game);
    final progress = target != null
        ? (hoursPlayed / target).clamp(0.0, 1.0)
        : null;
    final hasHltb =
        game.essentialHours != null ||
        game.extendedHours != null ||
        game.completionistHours != null;
    final colors = Theme.of(context).colorScheme;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: _toolbarSolid ? scaffoldBg : Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: _toolbarSolid
            ? Tooltip(
                message: game.name,
                child: Text(game.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              )
            : null,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => context.pop(),
            ),
          ),
        ),
      ),
      body: CustomScrollView(
        controller: _scroll,
        slivers: _buildSlivers(
          context,
          game: game,
          hoursPlayed: hoursPlayed,
          target: target,
          progress: progress,
          hasHltb: hasHltb,
          colors: colors,
          scaffoldBg: scaffoldBg,
          dailyBudget: dailyBudget,
        ),
      ),
    );
  }

  List<Widget> _buildSlivers(
    BuildContext context, {
    required Game game,
    required double hoursPlayed,
    required double? target,
    required double? progress,
    required bool hasHltb,
    required ColorScheme colors,
    required Color scaffoldBg,
    required double dailyBudget,
  }) {
    return [
      _buildArtworkHeader(game, scaffoldBg),
      _buildDetailContent(
        context,
        game: game,
        hoursPlayed: hoursPlayed,
        target: target,
        progress: progress,
        hasHltb: hasHltb,
        colors: colors,
        dailyBudget: dailyBudget,
      ),
    ];
  }

  Widget _buildArtworkHeader(Game game, Color scaffoldBg) {
    return SliverToBoxAdapter(
      child: SizedBox(
        height: AppConstants.kDetailHeaderHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: 'artwork_${game.id}',
              child: ArtworkImage(
                url: game.artworkUrl,
                alignment: Alignment.topCenter,
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.25, 1.0],
                  colors: [Colors.transparent, scaffoldBg],
                ),
              ),
            ),
            Positioned.fill(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: kMaxContentWidth),
                  child: Padding(
                    padding: const EdgeInsets.all(
                        AppConstants.kArtworkTitlePadding),
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(
                        game.name,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: kDetailTitleSize,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          shadows: [
                            Shadow(blurRadius: 4, color: Colors.black87),
                            Shadow(blurRadius: 16, color: Colors.black54),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailContent(
    BuildContext context, {
    required Game game,
    required double hoursPlayed,
    required double? target,
    required double? progress,
    required bool hasHltb,
    required ColorScheme colors,
    required double dailyBudget,
  }) {
    return SliverToBoxAdapter(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
          child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPlaytimeSection(context, game, hoursPlayed, colors),
            _divider(colors),
            _buildTimeToBeatSection(context, game, hasHltb, colors),
            _divider(colors),
            _buildStatusSection(game, colors),
            if (hasHltb) ...[
              _divider(colors),
              _buildPlayStyleSection(game, colors),
              _divider(colors),
              _buildProgressSection(
                context,
                game,
                hoursPlayed,
                target,
                progress,
                colors,
                dailyBudget,
              ),
            ],
            _divider(colors),
            _buildRatingSection(context, game, colors),
            _divider(colors),
            _buildNotesSection(context, game),
          ],
        ),
      ),
        ),
      ),
    );
  }

  Widget _buildPlaytimeSection(
    BuildContext context,
    Game game,
    double hoursPlayed,
    ColorScheme colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const SectionLabel('Playtime'),
            const Spacer(),
            if (_canSyncPlaytime(game))
              IconButton(
                icon: Icon(Icons.sync, size: 18, color: colors.primary),
                tooltip: 'Sync from Steam',
                onPressed: _saving ? null : () => _syncPlaytimeFromSteam(game),
              ),
            EditIconButton(
              tooltip: 'Edit Playtime',
              onPressed: _saving
                  ? null
                  : () => _showPlaytimeDialog(context, game),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          hoursPlayed < 1
              ? '${game.playtimeMinutes} minutes played'
              : '${hoursPlayed.toStringAsFixed(1)} hours played',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            game.appId > 0 ? 'Synced from Steam' : 'Manually added',
            style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  Widget _buildTimeToBeatSection(
    BuildContext context,
    Game game,
    bool hasHltb,
    ColorScheme colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'TIME TO BEAT',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: colors.primary,
                      ),
                    ),
                    if (game.hltbName != null)
                      TextSpan(
                        text: ' (${game.hltbName} on HowLongToBeat)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (game.appId > 0)
              IconButton(
                icon: Icon(Icons.search, size: 18, color: colors.primary),
                tooltip: 'Update Time to Beat',
                onPressed: _saving
                    ? null
                    : () => context.push(
                        '/library/game/${game.id}/hltb',
                        extra: game,
                      ),
              ),
            EditIconButton(
              tooltip: 'Edit Time to Beat',
              onPressed: _saving ? null : () => _showHltbDialog(context, game),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (hasHltb)
          HltbChipRow(
            chips: [
              if (game.essentialHours != null)
                HltbChip(
                  label: 'Essential',
                  hours: game.essentialHours!,
                  color: colors.primary,
                ),
              if (game.extendedHours != null)
                HltbChip(
                  label: 'Extended',
                  hours: game.extendedHours!,
                  color: colors.secondary,
                ),
              if (game.completionistHours != null)
                HltbChip(
                  label: 'Completionist',
                  hours: game.completionistHours!,
                  color: colors.tertiary,
                ),
            ],
          )
        else
          Text(
            'No data — tap edit to add.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
          ),
      ],
    );
  }

  Widget _buildStatusSection(Game game, ColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Status'),
        const SizedBox(height: 12),
        ToggleRow<GameStatus>(
          options: [
            const ToggleOption(
              value: GameStatus.backlog,
              label: 'Backlog',
              icon: Icons.inbox_outlined,
            ),
            const ToggleOption(
              value: GameStatus.playing,
              label: 'Playing',
              icon: Icons.play_circle_outline,
            ),
            const ToggleOption(
              value: GameStatus.completed,
              label: 'Completed',
              icon: Icons.check_circle_outline,
            ),
          ],
          selected: game.status.toGameStatus,
          onChanged: _saving ? null : (s) => _setStatus(game, s),
        ),
      ],
    );
  }

  Widget _buildPlayStyleSection(Game game, ColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Play Style'),
        const SizedBox(height: 12),
        ToggleRow<PlayStyle>(
          options: [
            ToggleOption(
              value: PlayStyle.essential,
              label: 'Essential',
              enabled: game.essentialHours != null,
            ),
            ToggleOption(
              value: PlayStyle.extended,
              label: 'Extended',
              enabled: game.extendedHours != null,
            ),
            ToggleOption(
              value: PlayStyle.completionist,
              label: 'Completionist',
              enabled: game.completionistHours != null,
            ),
          ],
          selected: game.playStyle.toPlayStyle,
          onChanged: _saving ? null : (s) => _setPlayStyle(game, s),
        ),
      ],
    );
  }

  Widget _buildProgressSection(
    BuildContext context,
    Game game,
    double hoursPlayed,
    double? target,
    double? progress,
    ColorScheme colors,
    double dailyBudget,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Progress'),
        const SizedBox(height: 12),
        if (progress != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              backgroundColor: colors.primary.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation(
                progressColor(progress, colors),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                hoursPlayed < 1
                    ? '${game.playtimeMinutes}m played'
                    : '${hoursPlayed.toStringAsFixed(1)}h played',
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
              Text(
                '${(progress * 100).toStringAsFixed(0)}%  ·  ${target!.toStringAsFixed(1)}h goal',
                style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
              ),
            ],
          ),
          if (dailyBudget > 0 && progress < 1.0) ...[
            const SizedBox(height: 6),
            Builder(
              builder: (context) {
                final label = _finishByLabel(target, hoursPlayed, dailyBudget);
                if (label.isEmpty) return const SizedBox.shrink();
                return Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.primary,
                    fontStyle: FontStyle.italic,
                  ),
                );
              },
            ),
          ],
        ] else
          Text(
            'No estimate for the selected play style.',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
          ),
      ],
    );
  }

  Widget _buildRatingSection(
    BuildContext context,
    Game game,
    ColorScheme colors,
  ) {
    final tt = Theme.of(context).textTheme;
    // What the slider currently shows: the drag position, else the saved value.
    final shownRating = _draftRating != null
        ? (_draftRating == 0 ? null : _draftRating!.toInt())
        : game.rating;
    // TODO: use isMobile to size the slider thumb or change number of columns
    // ignore: unused_local_variable
    final isMobile = context.isMobileOS;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.star_outline,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('Rating', style: tt.titleSmall)),
                Text(
                  shownRating != null ? '$shownRating/10' : 'Not set',
                  style: tt.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: shownRating != null
                        ? colors.primary
                        : colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              ),
              child: Slider(
                value: _draftRating ?? (game.rating?.toDouble() ?? 0),
                min: 0,
                max: 10,
                divisions: 10,
                label: shownRating == null ? 'Not set' : '$shownRating',
                semanticFormatterCallback: (v) =>
                    v == 0 ? 'Not set' : '${v.round()} out of 10',
                // Stays live while another save is in flight, so the final
                // position is never dropped.
                onChanged: (val) => setState(() => _draftRating = val),
                onChangeEnd: (val) => _commitRating(game, val),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotesSection(BuildContext context, Game game) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const SectionLabel('Notes'),
            const Spacer(),
            EditIconButton(
              tooltip: 'Edit notes',
              onPressed: _saving ? null : () => _showNotesDialog(context, game),
            ),
          ],
        ),
        const SizedBox(height: 8),
        NotesSection(
          notes: game.notes,
          saving: _saving,
          onEdit: () => _showNotesDialog(context, game),
        ),
      ],
    );
  }

  static Widget _divider(ColorScheme colors) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Divider(
      height: 1,
      thickness: 0.4,
      color: colors.outlineVariant.withValues(alpha: 0.7),
    ),
  );
}
