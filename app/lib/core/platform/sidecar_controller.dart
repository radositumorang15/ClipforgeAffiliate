import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

class BackendConnection {
  const BackendConnection({
    required this.baseUrl,
    required this.token,
    this.apiVersion = '1',
    this.isSidecar = false,
  });

  final String baseUrl;
  final String token;
  final String apiVersion;
  final bool isSidecar;

  String fileUrl(String relativePath) {
    final clean = relativePath.startsWith('/') ? relativePath.substring(1) : relativePath;
    return '$baseUrl/api/v1/files/$clean';
  }

  Map<String, String> get authHeaders => {
        'Authorization': 'Bearer $token',
      };
}

class SidecarController {
  SidecarController();

  final _log = Logger('SidecarController');
  Process? _process;

  static const _envUrl = String.fromEnvironment('BACKEND_URL');
  static const _envToken = String.fromEnvironment('BACKEND_TOKEN');

  Future<BackendConnection> start() async {
    // 1. Explicit dev or mobile/tablet remote backend override
    if (_envUrl.isNotEmpty) {
      _log.info('Menyambung ke backend via BACKEND_URL: $_envUrl');
      return BackendConnection(
        baseUrl: _envUrl.endsWith('/') ? _envUrl.substring(0, _envUrl.length - 1) : _envUrl,
        token: _envToken,
        isSidecar: false,
      );
    }

    // 2. On web / mobile platforms, connect to default localhost/LAN dev server
    if (kIsWeb || !(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      return const BackendConnection(
        baseUrl: 'http://127.0.0.1:47890',
        token: _envToken,
        isSidecar: false,
      );
    }

    // 3. On Desktop, locate and spawn Rust sidecar binary
    final exePath = _findSidecarBinary();
    if (exePath == null) {
      _log.warning('Binary sidecar tidak ditemukan, fallback ke http://127.0.0.1:47890');
      return const BackendConnection(
        baseUrl: 'http://127.0.0.1:47890',
        token: _envToken,
        isSidecar: false,
      );
    }

    _log.info('Menjalankan sidecar: $exePath');
    final process = await Process.start(exePath, ['--sidecar']);
    _process = process;

    final completer = Completer<BackendConnection>();
    late StreamSubscription<String> sub;
    sub = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      try {
        final jsonMap = jsonDecode(line) as Map<String, dynamic>;
        if (jsonMap['event'] == 'ready' && !completer.isCompleted) {
          final port = jsonMap['port'] as int;
          final token = jsonMap['token'] as String;
          final apiVersion = (jsonMap['api_version'] ?? '1').toString();
          completer.complete(
            BackendConnection(
              baseUrl: 'http://127.0.0.1:$port',
              token: token,
              apiVersion: apiVersion,
              isSidecar: true,
            ),
          );
          sub.cancel();
        }
      } catch (_) {}
    });

    process.stderr.transform(utf8.decoder).listen((msg) {
      _log.fine('[sidecar] $msg');
    });

    return completer.future.timeout(
      const Duration(seconds: 15),
      onTimeout: () => throw TimeoutException('Backend sidecar timeout setelah 15 detik'),
    );
  }

  String? _findSidecarBinary() {
    final binaryName = Platform.isWindows ? 'affiliateclip-server.exe' : 'affiliateclip-server';
    final candidates = [
      '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}$binaryName',
      '../backend/target/release/$binaryName',
      '../backend/target/debug/$binaryName',
      'backend/target/release/$binaryName',
      'backend/target/debug/$binaryName',
    ];
    for (final c in candidates) {
      if (File(c).existsSync()) return File(c).absolute.path;
    }
    return null;
  }

  void dispose() {
    _process?.kill();
    _process = null;
  }
}

final sidecarControllerProvider = Provider<SidecarController>((ref) {
  final ctrl = SidecarController();
  ref.onDispose(ctrl.dispose);
  return ctrl;
});

final backendConnectionProvider = FutureProvider<BackendConnection>((ref) async {
  return ref.read(sidecarControllerProvider).start();
});
