import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart' show SharePlus, ShareParams, ShareResultStatus;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../providers/auth_provider.dart';
import '../../providers/database_provider.dart';
import '../../providers/library_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/steam_profile_provider.dart';
import '../../util/platform.dart';
import '../../util/text_scale.dart';
import '../../providers/theme_provider.dart';
import '../../theme.dart' show AppFont;
import '../../services/app_logger.dart';
import '../../services/export_import_service.dart';
import '../../services/import_merge.dart' show LocalGameMatcher;
import '../onboarding_screen.dart';

final _packageInfoProvider = FutureProvider<PackageInfo>(
  (_) => PackageInfo.fromPlatform(),
);

Future<void> _copySteamId(BuildContext context, String steamId) async {
  await Clipboard.setData(ClipboardData(text: steamId));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Steam ID copied')));
}

class SettingsTab extends ConsumerWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authAsync = ref.watch(authProvider);
    final themeMode = ref.watch(themeProvider);
    final font = ref.watch(appFontProvider);
    final syncState = ref.watch(syncStateProvider);
    final isGuest = authAsync.asData?.value.steamId == AuthNotifier.guestSteamId;
    final settingsAsync = ref.watch(settingsStreamProvider);

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _sectionHeader(context, 'ACCOUNT'),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: authAsync.when(
            loading: () => const ListTile(title: Text('Loading…')),
            error: (_, _) => const ListTile(title: Text('Could not load this setting')),
            data: (auth) {
              final isGuest = auth.steamId == AuthNotifier.guestSteamId;
              if (isGuest) {
                return ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Guest Mode'),
                  subtitle: const Text(
                    'Your library stays on this phone',
                  ),
                  trailing: FilledButton(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      builder: (_) => const SignInSheet(),
                    ),
                    child: const Text('Sign In'),
                  ),
                );
              }
              final steamId = auth.steamId;
              final name = ref.watch(steamNameProvider).value; // keeps the old name while reloading
              return Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      name ?? 'Steam Account',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: const Text('Signed in with Steam'),
                    trailing: TextButton(
                      onPressed: () => _confirmSignOut(context, ref),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      child: const Text('Sign Out'),
                    ),
                  ),
                  if (steamId != null) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.badge_outlined),
                      title: const Text('Steam ID'),
                      subtitle: SelectableText(
                        steamId,
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.copy_outlined),
                        tooltip: 'Copy Steam ID',
                        onPressed: () => _copySteamId(context, steamId),
                      ),
                      onTap: () => _copySteamId(context, steamId),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        _sectionHeader(context, 'LIBRARY'),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              ListTile(
                leading: syncState.status == SyncStatus.syncing
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        syncState.status == SyncStatus.error
                            ? Icons.error_outline
                            : Icons.sync,
                        color: syncState.status == SyncStatus.error
                            ? Theme.of(context).colorScheme.error
                            : null,
                      ),
                title: const Text('Re-sync Library'),
                subtitle: Text(
                  isGuest ? 'Sign in with Steam to enable' : _syncSubtitle(syncState),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: isGuest || syncState.status == SyncStatus.syncing
                    ? null
                    : () => ref.read(syncStateProvider.notifier).sync(),
              ),
              const Divider(height: 1),
              // Default Play Style
              settingsAsync.when(
                loading: () => const ListTile(title: Text('Loading…')),
                error: (_, _) => const ListTile(title: Text('Could not load this setting')),
                data: (settings) {
                  final threshold =
                      settings?.completionThreshold ?? 'essential';
                  return _SettingRow(
                    icon: Icons.flag_outlined,
                    title: 'Playstyle',
                    subtitle: 'Default for games without their own; each game can override it',
                    button: _OptionPicker<String>(
 options: const [
          ('essential', 'Essential'),
          ('extended', 'Extended'),
          ('completionist', 'Completionist'),
        ],
 selected: threshold,
 onChanged: ref.read(setDefaultPlayStyleProvider),
 ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _sectionHeader(context, 'APPEARANCE'),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              _SettingRow(
                icon: themeMode == ThemeMode.dark
                    ? Icons.dark_mode
                    : themeMode == ThemeMode.light
                        ? Icons.light_mode
                        : Icons.brightness_auto,
                title: 'Theme',
                subtitle: themeMode == ThemeMode.dark
                    ? 'Dark'
                    : themeMode == ThemeMode.light
                        ? 'Light'
                        : 'System default',
                button: _OptionPicker<ThemeMode>(
 options: const [(ThemeMode.light, 'Light'), (ThemeMode.system, 'System'), (ThemeMode.dark, 'Dark')],
 selected: themeMode,
 onChanged: ref.read(themeProvider.notifier).setTheme,
 ),
              ),
              const Divider(height: 1),
              _SettingRow(
                icon: Icons.text_fields,
                title: 'Font',
                subtitle: font.label,
                button: _FontPicker(
                  width: context.isMobileOS ? null : 220,
                  selected: font,
                  onChanged: (f) =>
                      ref.read(appFontProvider.notifier).setFont(f),
                ),
              ),
              if (!context.isMobileOS) ...[
                const Divider(height: 1),
                _SettingRow(
                  icon: Icons.navigation_outlined,
                  title: 'Navigation Position',
                  subtitle: 'Choose where navigation appears',
                  button: _OptionPicker<NavigationPosition>(
 options: const [(NavigationPosition.top, 'Top'), (NavigationPosition.left, 'Left'), (NavigationPosition.right, 'Right')],
 selected: ref.watch(navigationPositionProvider),
 onChanged: ref.read(navigationPositionProvider.notifier).setPosition,
 ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _sectionHeader(context, 'DATA'),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.upload_file_outlined),
                title: const Text('Export Library (JSON)'),
                subtitle: const Text('Save your library as a JSON backup'),
                onTap: () => _export(context, ref),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.table_chart_outlined),
                title: const Text('Export Library (CSV)'),
                subtitle: const Text('Export to spreadsheet format'),
                onTap: () => _exportCsv(context, ref),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.file_download_outlined),
                title: const Text('Import Library'),
                subtitle: const Text('Restore from a JSON backup'),
                onTap: () => _import(context, ref),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                title: Text(
                  'Clear All Data',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                subtitle: const Text('Permanently delete all games and settings'),
                onTap: () => _showClearDataConfirmation(context, ref),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _sectionHeader(context, 'ABOUT'),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: ref.watch(_packageInfoProvider).when(
            loading: () => const ListTile(title: Text('Loading…')),
            error: (_, _) => const ListTile(title: Text('BacklogForge')),
            data: (info) => ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('BacklogForge'),
              subtitle: Text('Version ${info.version}'),
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  String _syncSubtitle(SyncState syncState) {
    if (syncState.status == SyncStatus.syncing) {
      if (syncState.hltbTotal != null) {
        return 'Fetching Time to Beat data (${syncState.hltbCurrent}/${syncState.hltbTotal})…';
      }
      return 'Fetching library from Steam…';
    }
    if (syncState.status == SyncStatus.error) {
      return syncState.errorMessage ?? 'Sync failed';
    }
    return 'Sync your Steam library and Time to Beat data';
  }

  Widget _sectionHeader(BuildContext context, String label) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 16, 4),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                letterSpacing: 1.2,
              ),
        ),
      );

  /// Saves [content] as [filename]. Desktop asks where to save; Android and iOS
  /// have no save dialog, so the file goes to the system share sheet (Files,
  /// Drive, email and so on). Returns false when the user backed out.
  Future<bool> _saveFile(
      BuildContext context, String filename, String content) async {
    if (context.isMobileOS) {
      final dir = await getTemporaryDirectory();
      final path = p.join(dir.path, filename);
      await ExportImportService.writeToPath(path, content);
      final result = await SharePlus.instance
          .share(ShareParams(files: [XFile(path)], subject: filename));
      return result.status != ShareResultStatus.dismissed;
    }
    final location = await getSaveLocation(
      suggestedName: filename,
      confirmButtonText: 'Save',
    );
    if (location == null) return false;
    await ExportImportService.writeToPath(location.path, content);
    return true;
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authProvider).asData?.value;
    final steamId = auth?.steamId;
    if (steamId == null) return;

    try {
      final db = ref.read(databaseProvider);
      final games = await db.gamesDao.getAllGames(steamId);
      final json = ExportImportService.buildExportJson(steamId, games);
      if (!context.mounted) return;
      final saved = await _saveFile(
          context, ExportImportService.buildFilename(), json);
      if (!saved || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Exported ${games.length} games')),
      );
    } catch (e, st) {
      AppLogger.instance.warning('Export failed: $e\n$st');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export the library')),
        );
      }
    }
  }

  Future<void> _exportCsv(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authProvider).asData?.value;
    final steamId = auth?.steamId;
    if (steamId == null) return;

    try {
      final db = ref.read(databaseProvider);
      final games = await db.gamesDao.getAllGames(steamId);
      final csv = ExportImportService.buildExportCsv(steamId, games);
      if (!context.mounted) return;
      final saved = await _saveFile(
          context, ExportImportService.buildCsvFilename(), csv);
      if (!saved || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Exported ${games.length} games as CSV')),
      );
    } catch (e, st) {
      AppLogger.instance.warning('CSV export failed: $e\n$st');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export the library')),
        );
      }
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authProvider).asData?.value;
    final steamId = auth?.steamId;
    if (steamId == null) return;

    try {
      const typeGroup = XTypeGroup(label: 'JSON', extensions: ['json']);
      final file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (file == null) return;

      if (await file.length() > ExportImportService.maxImportBytes) {
        throw const FormatException('The file is too large');
      }
      final rawContent = await file.readAsString();

      final backupSteamId = ExportImportService.readBackupSteamId(rawContent);
      final companions = ExportImportService.parseImportJson(rawContent);

      // Dry-run: diff against current library to show added/updated counts.
      final db = ref.read(databaseProvider);
      final existing = await db.gamesDao.getAllGames(steamId);
      final matcher = LocalGameMatcher(existing);
      int toAdd = 0, toUpdate = 0;
      for (final c in companions) {
        if (matcher.match(c) != null) {
          toUpdate++;
        } else {
          toAdd++;
        }
      }

      final steamIdMismatch =
          backupSteamId != null && backupSteamId != steamId;

      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Import library?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (steamIdMismatch) ...[
                _PreviewRow(
                  icon: Icons.warning_amber_outlined,
                  label: 'This backup belongs to a different Steam account.',
                  color: Theme.of(ctx).colorScheme.error,
                ),
                const SizedBox(height: 10),
              ],
              _PreviewRow(icon: Icons.add_circle_outline,
                  label: '$toAdd new game${toAdd == 1 ? '' : 's'} will be added'),
              const SizedBox(height: 6),
              _PreviewRow(icon: Icons.merge_type,
                  label: '$toUpdate existing game${toUpdate == 1 ? '' : 's'} will be merged'),
              if (toUpdate > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Notes, ratings and dates you already have are kept unless the file has its own.',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 12),
              Text('Total in file: ${companions.length}',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Import'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      final count = await db.gamesDao.importGames(steamId, companions);
      await db.gamesDao.recalculateAllStatuses(steamId);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Imported $count games')),
        );
      }
    } on FormatException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Invalid backup file: ${e.message}')),
        );
      }
    } catch (e, st) {
      AppLogger.instance.warning('Import failed: $e\n$st');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not import the file')),
        );
      }
    }
  }

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
            'Your library stays on this device. Sign in again to pick it up.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sign Out')),
        ],
      ),
    );
    if (ok == true) await ref.read(authProvider.notifier).signOut();
  }

  Future<void> _showClearDataConfirmation(BuildContext context, WidgetRef ref) async {
    final auth = ref.read(authProvider).asData?.value;
    final steamId = auth?.steamId;
    if (steamId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Data?'),
        content: const Text(
          'This will permanently delete all games, settings, and data. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Clear All Data'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      // Games, settings row and every saved preference, in one go.
      await ref.read(clearAllDataProvider)(steamId);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All data cleared')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not clear the data')),
        );
      }
    }
  }
}

/// A settings row that renders inline (icon + text + button) on desktop,
/// and stacked (icon + text above, full-width button below) on mobile.
/// Drop-down of the available fonts; each entry is drawn in its own typeface
/// so the choice previews itself.
class _FontPicker extends StatelessWidget {
  const _FontPicker({
    required this.selected,
    required this.onChanged,
    this.width,
  });

  /// Fixed width where the row gives no bounds (desktop); null = fill.
  final double? width;

  final AppFont selected;
  final ValueChanged<AppFont> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: Border.all(color: cs.outline),
        borderRadius: BorderRadius.circular(24),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<AppFont>(
          value: selected,
          isExpanded: true,
          borderRadius: BorderRadius.circular(16),
          items: [
            for (final f in AppFont.values)
              DropdownMenuItem(
                value: f,
                child: Text(f.label, style: TextStyle(fontFamily: f.family)),
              ),
          ],
          onChanged: (f) {
            if (f != null) onChanged(f);
          },
        ),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.button,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final isMobile = context.isMobileOS;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: tt.bodyLarge?.copyWith(color: cs.onSurface)),
        Text(subtitle, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: isMobile
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 20, color: cs.onSurfaceVariant),
                    const SizedBox(width: 12),
                    Expanded(child: label),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(width: double.infinity, child: button),
              ],
            )
          : Row(
              children: [
                Icon(icon, size: 20, color: cs.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(child: label),
                const SizedBox(width: 12),
                button,
              ],
            ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow({required this.icon, required this.label, this.color});
  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Icon(icon, size: 16, color: c),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: color)),
        ),
      ],
    );
  }
}

/// A short list of exclusive choices. A segmented button when there is room;
/// at large text the segments would break words mid-word, so the choices
/// become chips that wrap onto as many lines as they need.
class _OptionPicker<T> extends StatelessWidget {
  const _OptionPicker({
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    // Chips also when a label is long: a segment would break the word mid-way
    // ("Completionis / t") on a phone-width screen.
    if (isLargeText(context) || options.any((o) => o.$2.length > 10)) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (value, label) in options)
            ChoiceChip(
              label: Text(label),
              selected: value == selected,
              onSelected: (_) => onChanged(value),
            ),
        ],
      );
    }
    return SegmentedButton<T>(
      showSelectedIcon: false,
      segments: [
        for (final (value, label) in options)
          ButtonSegment(value: value, label: Text(label)),
      ],
      selected: {selected},
      onSelectionChanged: (s) => onChanged(s.first),
    );
  }
}
