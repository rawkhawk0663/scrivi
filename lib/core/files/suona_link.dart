import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Verbindung zu Suona (Noten lernen, gleiche Familie): Scrivi legt ein Lied (Titel, Akkord pro
/// Takt, Melodie; siehe `SuonaExport`) in den Eingang `<Dokumente>/Suona-Eingang/<Kennung>.json`.
/// Suona übernimmt es nur auf Knopfdruck im Lehrerbereich. Ordner- und Dateinamen nie übersetzen.
class SuonaLink {
  SuonaLink._();

  static const inboxName = 'Suona-Eingang';

  /// Nur am Computer: Unter Android haben die Apps keinen gemeinsamen Ordner.
  static bool get available => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  static Future<Directory> inbox() async =>
      Directory(p.join((await getApplicationDocumentsDirectory()).path, inboxName));

  /// Gleichbleibende Kennung für eine Datei (so ersetzt Suona ein nochmals gesendetes Lied).
  static String idFor(String path) {
    var h = 0xcbf29ce484222325;
    for (final c in utf8.encode(p.normalize(path).toLowerCase())) {
      h = (h ^ c) * 0x100000001b3;
    }
    return h.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  /// Paket schreiben (erst Zwischendatei, dann umbenennen). [into]: anderer Eingang (für Tests).
  static Future<void> send(Map<String, dynamic> package, {Directory? into}) async {
    final dir = into ?? await inbox();
    await dir.create(recursive: true);
    final f = File(p.join(dir.path, '${package['id']}.json'));
    final tmp = File('${f.path}.neu');
    await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(package), flush: true);
    await tmp.rename(f.path);
  }
}
