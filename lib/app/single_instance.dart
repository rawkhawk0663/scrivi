import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:window_manager/window_manager.dart';

/// Nur ein Scrivi-Fenster: Wird Scrivi mit einer Datei gestartet (Doppelklick, „In Scrivi bearbeiten“
/// aus Volti), obwohl es schon läuft, gibt der neue Start die Datei an das laufende Scrivi weiter und
/// beendet sich. Das laufende öffnet sie in einem Reiter und kommt nach vorne.
///
/// Verbindung nur auf diesem Computer (127.0.0.1), eine Zeile pro Datei.
class SingleInstance {
  SingleInstance._();

  static const _port = 47613;

  /// Dateien, die ein weiterer Start weitergegeben hat.
  static final requests = StreamController<String>.broadcast();

  static bool get _desktop => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// Läuft schon ein Scrivi? Dann [path] weitergeben und true zurückgeben.
  static Future<bool> handOver(String path) async {
    if (!_desktop) return false;
    try {
      final s = await Socket.connect(InternetAddress.loopbackIPv4, _port, timeout: const Duration(milliseconds: 400));
      s.write('scrivi-open ${base64Url.encode(utf8.encode(path))}\n');
      await s.flush();
      await s.close();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Auf weitere Starts hören (nur das erste Scrivi bekommt die Verbindung).
  static Future<void> listen() async {
    if (!_desktop) return;
    try {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, _port);
      server.listen((socket) {
        socket
            .cast<List<int>>()
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(
              (line) async {
                if (!line.startsWith('scrivi-open ')) return;
                try {
                  final path = utf8.decode(base64Url.decode(line.substring(12).trim()));
                  requests.add(path);
                  await windowManager.show();
                  await windowManager.focus();
                } catch (_) {}
              },
              onError: (_) {},
              cancelOnError: true,
            );
      });
    } catch (_) {
      // Besetzt (z. B. von einem anderen Programm): dann eben ohne Weitergabe
    }
  }
}
