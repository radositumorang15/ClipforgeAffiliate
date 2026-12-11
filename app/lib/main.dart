import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';
import 'app.dart';
import 'core/error/app_exception.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  Logger.root.level = kDebugMode ? Level.INFO : Level.WARNING;
  Logger.root.onRecord.listen((rec) {
    debugPrint('[${rec.level.name}] ${rec.loggerName}: ${rec.message}');
  });

  // Configure desktop window minimum size (DESIGN 5: 960x640, mobile/web unaffected)
  if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      size: Size(1280, 820),
      minimumSize: Size(420, 640),
      center: true,
      title: 'AffiliateClip',
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(
    ProviderScope(
      // Riverpod 3 custom retry policy (PRD 7.10): retry only NetworkException up to 3 times
      retry: (retryCount, error) {
        if (error is NetworkException && retryCount < 3) {
          return Duration(milliseconds: 500 * (retryCount + 1));
        }
        return null;
      },
      child: const AffiliateClipApp(),
    ),
  );
}
