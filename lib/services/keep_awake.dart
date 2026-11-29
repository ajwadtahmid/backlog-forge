import 'package:wakelock_plus/wakelock_plus.dart';
import 'app_logger.dart';

/// Keeps the screen on while a long job runs.
///
/// A library sync can take minutes (one HowLongToBeat lookup per new game). If
/// the display times out, the OS throttles the app and the sync stalls, so the
/// sync holds the screen awake until it finishes.
///
/// Failing to acquire the lock must never fail the job, so every call is
/// guarded (the plugin is also absent on some platforms and in tests).
abstract final class KeepAwake {
  static Future<void> on() => _set(true);
  static Future<void> off() => _set(false);

  static Future<void> _set(bool enable) async {
    try {
      await (enable ? WakelockPlus.enable() : WakelockPlus.disable());
    } catch (e) {
      AppLogger.instance.warning(
          'Could not ${enable ? 'hold' : 'release'} the screen lock', e);
    }
  }
}
