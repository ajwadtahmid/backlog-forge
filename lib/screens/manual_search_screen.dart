import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants.dart';
import '../providers/search_provider.dart';
import '../providers/database_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/game_actions_provider.dart';
import '../services/app_logger.dart';
import '../services/hltb/hltb_names.dart';
import '../widgets/hltb_search_body.dart';
import '../models/time_to_beat.dart';

class ManualSearchScreen extends ConsumerStatefulWidget {
  const ManualSearchScreen({super.key});

  @override
  ConsumerState<ManualSearchScreen> createState() => _ManualSearchScreenState();
}

class _ManualSearchScreenState extends ConsumerState<ManualSearchScreen> {
  late final TextEditingController _searchController;
  Timer? _debounce;
  String _addingGameName = '';
  Set<String> _addedGames = {};
  Set<String> _manualGames = {};

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    // Clear any results left over from a previous visit to this screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(searchProvider.notifier).clear();
      unawaited(_loadAddedGames()); // logs its own failures
    });
  }

  Future<void> _loadAddedGames() async {
    try {
      final db = ref.read(databaseProvider);
      final auth = await ref.read(authProvider.future);
      final steamId = auth.steamId ?? '';
      final games = await db.gamesDao.getAllGames(steamId);
      if (mounted) {
        setState(() {
          _addedGames = games.map((g) => HltbNames.normalise(g.name)).toSet();
          _manualGames = {
            for (final g in games)
              if (g.appId < 0) HltbNames.normalise(g.name),
          };
        });
      }
    } catch (e) {
      AppLogger.instance.error('Failed to load added games', e);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(AppConstants.kSearchDebounce, () {
      unawaited(ref.read(searchProvider.notifier).search(query));
    });
  }

  Future<void> _addGameToBacklog(
    String gameName,
    double? essential,
    double? extended,
    double? completionist, {
    String? artworkUrl,
    int? hltbGameId,
  }) async {
    if (_addingGameName.isNotEmpty) return;

    setState(() => _addingGameName = gameName);
    try {
      final db = ref.read(databaseProvider);
      final auth = await ref.read(authProvider.future);
      final steamId = auth.steamId ?? '';

      final existing = await db.gamesDao.findByName(gameName, steamId);
      if (existing != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('"$gameName" is already in your library')),
          );
        }
        if (mounted) setState(() => _addingGameName = '');
        return;
      }

      // Normalized duplicate check: catches near-matches like "Witcher 3" vs "The Witcher 3"
      final allGames = await db.gamesDao.getAllGames(steamId);
      final normalizedInput = HltbNames.normalise(gameName);
      final similar = allGames
          .where((g) => HltbNames.normalise(g.name) == normalizedInput)
          .toList();
      if (similar.isNotEmpty && mounted) {
        final shouldAdd = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Possible Duplicate'),
            content: Text(
              '"${similar.first.name}" is already in your library and looks very similar.\n\nAdd "$gameName" anyway?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Add Anyway'),
              ),
            ],
          ),
        );
        if (shouldAdd != true) {
          if (mounted) setState(() => _addingGameName = '');
          return;
        }
      }

      final timeToBeat = essential != null ||
              extended != null ||
              completionist != null ||
              hltbGameId != null
          ? TimeToBeat(
              essentialHours: essential,
              extendedHours: extended,
              completionistHours: completionist,
              hltbGameId: hltbGameId,
            )
          : null;

      await db.gamesDao.addManualGame(
        gameName,
        timeToBeat,
        steamId,
        artworkUrl: artworkUrl,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Added "$gameName" to backlog')),
        );
        setState(() {
          _addedGames.add(HltbNames.normalise(gameName));
          _manualGames.add(HltbNames.normalise(gameName));
        });
      }
    } catch (e, st) {
      AppLogger.instance.error('Failed to add game "$gameName"', e, st);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to add game. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _addingGameName = '');
    }
  }

  Future<void> _showRemoveConfirmation(String gameName) async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete from library?'),
        content: Text('Delete "$gameName" from your library?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (shouldRemove == true && mounted) {
      try {
        final db = ref.read(databaseProvider);
        final auth = await ref.read(authProvider.future);
        final steamId = auth.steamId ?? '';

        // Only a manually added game can be removed here; a Steam game with
        // the same name is managed by sync and keeps its notes and rating.
        final game = await db.gamesDao.findManualByName(gameName, steamId);
        if (game != null) {
          await ref.read(gameActionsProvider).deleteGame(game);
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Deleted "$gameName" from your library')),
          );
          // A Steam game of the same name may remain, so re-read the library.
          await _loadAddedGames();
        }
      } catch (e, st) {
        AppLogger.instance.error('Failed to remove game "$gameName"', e, st);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not delete the game. Please try again.')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final searchState = ref.watch(searchProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Search & Add Games'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              maxLength: AppConstants.kMaxQueryLength,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Search HowLongToBeat...',
                prefixIcon: const Icon(Icons.search),
                counterText: '',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
          Expanded(
            child: HltbSearchBody(
              searchState: searchState,
              query: _searchController.text,
              onRetry: () => unawaited(ref
                  .read(searchProvider.notifier)
                  .search(_searchController.text)),
              trailingBuilder: (result) {
                final isAdded = _addedGames.contains(HltbNames.normalise(result.name));
                if (_addingGameName == result.name) {
                  return const SizedBox(
                    width: 40,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  );
                }
                if (isAdded) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Semantics(
                        label: 'In your library',
                        child: Icon(Icons.check,
                            color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                      // Only games added here can be removed here.
                      if (_manualGames.contains(HltbNames.normalise(result.name)))
                        IconButton(
                          icon: Icon(Icons.close,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant),
                          tooltip: 'Delete from library',
                          onPressed: () => _showRemoveConfirmation(result.name),
                        ),
                    ],
                  );
                }
                return IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: 'Add to backlog',
                  onPressed: () => _addGameToBacklog(
                        result.name,
                        result.essentialHours,
                        result.extendedHours,
                        result.completionistHours,
                        artworkUrl: result.artworkUrl,
                        hltbGameId: result.hltbGameId,
                      ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
