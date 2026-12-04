import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// Singleton logger. Writes timestamped lines to a persistent log file in the
/// app's support directory and mirrors output to the debug console in debug builds.
///
/// Call [init] once at app startup before using any log methods.
/// The logger registers itself as a [WidgetsBindingObserver] so the file sink
/// is flushed whenever the app is backgrounded or detached, preventing log
/// loss on crash or force-quit.
class AppLogger with WidgetsBindingObserver {
  AppLogger._();
  static final instance = AppLogger._();

  IOSink? _sink;
  File? _file;

  static const int _kMaxLogBytes = 2 * 1024 * 1024; // 2 MB

  /// [directory] is for tests; the app uses its support directory.
  Future<void> init({Directory? directory}) async {
    try {
      final dir = directory ?? await getApplicationSupportDirectory();
      final file = _file = File('${dir.path}/backlogforge.log');
      // Truncate the log if it has grown too large so it doesn't fill storage.
      if (await file.exists() && await file.length() > _kMaxLogBytes) {
        await file.writeAsBytes(const [], mode: FileMode.write);
      }
      _sink = file.openWrite(mode: FileMode.append);
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {
      // Non-fatal — continue without file logging if the directory is unavailable.
    }
  }

  /// Sends uncaught errors to the log file (and on to whatever handled them
  /// before), so a crash leaves a trace for the user to share. Without this only
  /// errors the code chose to catch were ever written down.
  void installErrorHandlers() {
    final previousFlutter = FlutterError.onError;
    FlutterError.onError = (details) {
      error('Uncaught Flutter error: ${details.exceptionAsString()}',
          details.exception, details.stack);
      _flush().ignore();
      previousFlutter?.call(details);
    };
    final previousPlatform = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (e, st) {
      error('Uncaught error', e, st);
      _flush().ignore();
      // Not handled here: let the default handling (or the previous handler)
      // carry on as it would have.
      return previousPlatform?.call(e, st) ?? false;
    };
  }

  /// Empties the log file. Part of Clear All Data: the log can hold game titles
  /// and error text from earlier sessions.
  Future<void> clear() async {
    final file = _file;
    if (file == null) return;
    try {
      await _sink?.flush();
      await _sink?.close();
      await file.writeAsBytes(const [], mode: FileMode.write);
      _sink = file.openWrite(mode: FileMode.append);
    } catch (_) {
      // Non-fatal: leave logging as it was.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _flush().ignore();
    }
  }

  Future<void>? _flushing;
  final _pending = <String>[];

  /// Flushes the file sink. A flush binds the sink until it finishes and a write
  /// meanwhile would throw, so only one runs at a time and lines written in the
  /// meantime wait in [_pending] and go out as soon as it completes.
  Future<void> _flush() {
    final sink = _sink;
    if (sink == null) return Future.value();
    return _flushing ??= sink.flush().whenComplete(() {
      _flushing = null;
      for (final line in _pending) {
        _append(line);
      }
      _pending.clear();
    });
  }

  void _append(String line) {
    try {
      _sink?.writeln(line);
    } catch (_) {
      // Closed or otherwise unusable. A log line is never worth failing the
      // caller, least of all an error handler.
    }
  }

  void _write(String level, String message, [Object? error, StackTrace? stackTrace]) {
    final now = DateTime.now().toIso8601String();
    final buf = StringBuffer('[$level] $now $message');
    if (error != null) buf.write('\n  $error');
    if (stackTrace != null) buf.write('\n$stackTrace');
    final line = buf.toString();
    if (kDebugMode) debugPrint(line);
    if (_flushing != null) {
      _pending.add(line);
    } else {
      _append(line);
    }
  }

  void warning(String message, [Object? error]) => _write('WARN', message, error);
  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      _write('ERROR', message, error, stackTrace);
}
