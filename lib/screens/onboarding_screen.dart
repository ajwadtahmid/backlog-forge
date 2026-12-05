import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:drift/drift.dart' show Value;
import '../models/play_style.dart';
import '../providers/auth_provider.dart';
import '../providers/database_provider.dart';
import '../services/database/app_database.dart';
import 'setup_step.dart';
import '../services/api_config.dart';
import '../services/app_logger.dart';
import '../services/steam_auth_service.dart';

/// Steam's OpenID flow has to run in a browser. On mobile that browser must be
/// embedded — handing users to the system browser is rejected under App Store
/// guideline 4 — so we use an auth session (ASWebAuthenticationSession on iOS,
/// Chrome Auth Tab on Android), which also dismisses itself on callback.
///
/// Desktop keeps the loopback flow: there is no auth-session equivalent there,
/// and a local redirect server is reliable on a machine that isn't suspending
/// backgrounded processes.
bool get _isMobile => Platform.isIOS || Platform.isAndroid;

void _fail(
    WidgetRef ref, String stage, String message, Object e, StackTrace st) {
  AppLogger.instance.error('Steam sign-in failed during $stage', e, st);
  ref.read(authProvider.notifier).setError(message);
}

/// Verifies the OpenID response Steam produced, wherever it was captured.
Future<String?> _verifySteamResponse(
    WidgetRef ref, SteamAuthService svc, Uri redirect) async {
  try {
    final steamId = await svc.extractAndVerifySteamId(redirect);
    if (steamId == null) {
      AppLogger.instance.error(
        'Steam response did not verify (has_claimed_id='
        '${redirect.queryParameters.containsKey('openid.claimed_id')})',
      );
      ref.read(authProvider.notifier).failSignIn();
    }
    return steamId;
  } catch (e, st) {
    _fail(ref, 'Steam verification', 'Could not verify sign-in with Steam.', e, st);
    return null;
  }
}

/// Mobile: Steam redirects to the backend, which bounces the OpenID params to
/// the app's custom scheme. That ends the auth session and closes the browser
/// automatically. No local server is involved, so the OS suspending a
/// backgrounded app can't cause the redirect to be missed.
Future<String?> _runAuthSessionFlow(WidgetRef ref, SteamAuthService svc) async {
  final String callback;
  try {
    callback = await FlutterWebAuth2.authenticate(
      url: svc.buildBackendLoginUrl(ApiConfig.backendUrl).toString(),
      callbackUrlScheme: SteamAuthService.callbackScheme,
    );
  } on PlatformException catch (e, st) {
    // Dismissing the sheet is a deliberate back-out, not a failure: no id and
    // no error message.
    if (e.code == 'CANCELED') return null;
    _fail(ref, 'auth session', 'Could not open the Steam sign-in page.', e, st);
    return null;
  } catch (e, st) {
    _fail(ref, 'auth session', 'Sign-in did not complete. Please try again.', e, st);
    return null;
  }
  return _verifySteamResponse(ref, svc, Uri.parse(callback));
}

/// Desktop: Steam redirects to a short-lived loopback server owned by the app.
/// Each stage reports separately so a failure names the step it happened in.
Future<String?> _runLoopbackFlow(WidgetRef ref, SteamAuthService svc) async {
  final Uri loginUrl;
  try {
    loginUrl = await svc.buildLoginUrl();
  } catch (e, st) {
    _fail(ref, 'loopback bind', 'Could not start the local redirect server.', e, st);
    return null;
  }

  try {
    await launchUrl(loginUrl, mode: LaunchMode.externalApplication);
  } catch (e, st) {
    _fail(ref, 'browser launch', 'Could not open the Steam sign-in page.', e, st);
    return null;
  }

  final Uri redirect;
  try {
    redirect = await svc.awaitRedirect().timeout(const Duration(minutes: 2));
  } on TimeoutException {
    await svc.dispose();
    ref.read(authProvider.notifier).setError('Sign-in timed out — please try again.');
    return null;
  } catch (e, st) {
    await svc.dispose();
    _fail(ref, 'awaiting redirect', 'Sign-in did not complete. Please try again.', e, st);
    return null;
  }
  return _verifySteamResponse(ref, svc, redirect);
}

/// Returns the verified Steam id, or null when sign-in did not finish. On a
/// failure the reason is in [signInErrorProvider]; when the user simply backed
/// out, there is no message.
Future<String?> _runSteamSignIn(WidgetRef ref) {
  ref.read(signInErrorProvider.notifier).clear();
  final svc = SteamAuthService();
  return _isMobile ? _runAuthSessionFlow(ref, svc) : _runLoopbackFlow(ref, svc);
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  bool _busy = false;

  /// Set once someone has signed in (or chosen guest) and is on the setup
  /// step; they are not signed in to the app until that step is done.
  String? _pendingId;
  PlayStyle _initialStyle = PlayStyle.essential;
  double _initialBudget = 0;

  Future<void> _startSignIn() async {
    setState(() => _busy = true);
    try {
      final steamId = await _runSteamSignIn(ref);
      // A failure has already set its message; a cancel shows nothing.
      if (steamId == null) return;
      await _beginSetup(steamId);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Shows the setup step, starting from what this account already has so a
  /// returning user does not lose their choices.
  Future<void> _beginSetup(String steamId) async {
    final dao = ref.read(databaseProvider).settingsDao;
    await dao.seedIfAbsent(steamId);
    final saved = await dao.read(steamId);
    if (!mounted) return;
    setState(() {
      _initialStyle = saved.completionThreshold.toPlayStyle;
      _initialBudget = saved.dailyBudgetHours;
      _pendingId = steamId;
    });
  }

  Future<void> _finishSetup(PlayStyle style, double budget) async {
    final id = _pendingId;
    if (id == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(databaseProvider).settingsDao.write(
            AppSettingsCompanion(
              completionThreshold: Value(style.name),
              dailyBudgetHours: Value(budget),
            ),
            id,
          );
      await ref.read(authProvider.notifier).completeSignIn(id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final errorMsg = ref.watch(signInErrorProvider);

    if (_pendingId != null) {
      return SetupStep(
        key: ValueKey(_pendingId),
        initialStyle: _initialStyle,
        initialBudget: _initialBudget,
        busy: _busy,
        onContinue: _finishSetup,
        onBack: () => setState(() => _pendingId = null),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Brand ────────────────────────────────────────────────
                  Icon(Icons.videogame_asset_rounded,
                      size: 64, color: cs.primary),
                  const SizedBox(height: 16),
                  Text(
                    'BacklogForge',
                    textAlign: TextAlign.center,
                    style: tt.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Stop drowning in games.\nFind what to play next.',
                    textAlign: TextAlign.center,
                    style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
                  ),

                  const SizedBox(height: 36),

                  // ── Feature highlights ───────────────────────────────────
                  const _FeatureBullet(
                    icon: Icons.timer_outlined,
                    title: 'See how long every game will take',
                    body: 'HowLongToBeat data is pulled automatically — '
                        'know if you\'re looking at 6 hours or 60.',
                  ),
                  const SizedBox(height: 12),
                  const _FeatureBullet(
                    icon: Icons.bolt_outlined,
                    title: 'Find what\'s almost done',
                    body: 'Endgame mode surfaces games you\'re '
                        'already halfway through, so you can finally finish them.',
                  ),
                  const SizedBox(height: 12),
                  const _FeatureBullet(
                    icon: Icons.auto_awesome_outlined,
                    title: 'Auto-complete when you\'re done',
                    body: 'Once your playtime clears the finish line, '
                        'BacklogForge marks the game completed for you.',
                  ),

                  const SizedBox(height: 36),

                  // ── Sign-in ───────────────────────────────────────────────
                  FilledButton.icon(
                    onPressed: _busy ? null : _startSignIn,
                    icon: _busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2),
                          )
                        : const Icon(Icons.login),
                    label: Text(_busy ? 'Opening Steam…' : 'Sign in with Steam'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),

                  const SizedBox(height: 12),

                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            try {
                              await _beginSetup(AuthNotifier.guestSteamId);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Error: $e')),
                                );
                              }
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                    ),
                    child: const Text('Browse without Steam',
                        textAlign: TextAlign.center),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    'Guest mode lets you explore the app and add games manually. '
                    'Sign in later from Settings to sync your Steam library.',
                    textAlign: TextAlign.center,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),

                  if (errorMsg != null) ...[
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.errorContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline, color: cs.onErrorContainer, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              errorMsg,
                              style: tt.bodySmall?.copyWith(color: cs.onErrorContainer),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                ref.read(signInErrorProvider.notifier).clear(),
                            child: const Text('Dismiss'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureBullet extends StatelessWidget {
  const _FeatureBullet({
    required this.icon,
    required this.title,
    required this.body,
  });
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 20, color: cs.onPrimaryContainer),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(body,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Bottom sheet for signing in from within the app (guest → signed-in).
class SignInSheet extends ConsumerStatefulWidget {
  const SignInSheet({super.key});

  @override
  ConsumerState<SignInSheet> createState() => _SignInSheetState();
}

class _SignInSheetState extends ConsumerState<SignInSheet> {
  bool _busy = false;

  Future<void> _startSignIn() async {
    setState(() => _busy = true);
    try {
      final steamId = await _runSteamSignIn(ref);
      if (steamId == null) {
        // A cancel closes the sheet; a failure keeps it open with the reason.
        if (mounted && ref.read(signInErrorProvider) == null) {
          Navigator.pop(context);
        }
        return;
      }
      await ref.read(authProvider.notifier).completeSignIn(steamId);
      if (mounted && ref.read(signInErrorProvider) == null) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final error = ref.watch(signInErrorProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Sign In to BacklogForge',
            textAlign: TextAlign.center,
            style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Connect your Steam account to sync your library and playtime automatically.',
            textAlign: TextAlign.center,
            style: tt.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Text(
            'Games you added as a guest are kept separately. They are not '
            'merged into your Steam library, and they come back if you sign '
            'out and continue as a guest.',
            textAlign: TextAlign.center,
            style: tt.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              error,
              textAlign: TextAlign.center,
              style: tt.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _busy ? null : _startSignIn,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.login),
            label: Text(_busy ? 'Opening Steam…' : 'Sign in with Steam'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Browse without Steam'),
          ),
        ],
      ),
    );
  }
}
