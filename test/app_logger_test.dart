import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:backlogforge/services/app_logger.dart';

void main() {
  test('uncaught errors reach the log file and the earlier handlers', () async {
    final dir = await Directory.systemTemp.createTemp('bf_log');
    addTearDown(() => dir.delete(recursive: true));
    final savedFlutter = FlutterError.onError;
    final savedPlatform = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = savedFlutter;
      PlatformDispatcher.instance.onError = savedPlatform;
    });

    var flutterSeen = 0;
    var platformSeen = 0;
    FlutterError.onError = (_) => flutterSeen++;
    PlatformDispatcher.instance.onError = (_, _) {
      platformSeen++;
      return true;
    };

    await AppLogger.instance.init(directory: dir);
    AppLogger.instance.installErrorHandlers();

    FlutterError.onError!(FlutterErrorDetails(exception: StateError('widget boom')));
    final handled = PlatformDispatcher.instance.onError!(
        ArgumentError('async boom'), StackTrace.current);
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(flutterSeen, 1);
    expect(platformSeen, 1);
    expect(handled, isTrue);
    final log = File('${dir.path}/backlogforge.log').readAsStringSync();
    expect(log, contains('widget boom'));
    expect(log, contains('async boom'));
  });
}
