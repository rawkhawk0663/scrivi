import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'score_files.dart';

/// Verbindung zu Volti (Noten lesen, gleiche Familie): Scrivi legt ein Stück als PDF mit seinen
/// Angaben in den Eingang `<Dokumente>/Volti-Eingang/<Kennung>/`. Volti übernimmt es von dort in seine
/// Bibliothek (ein Stück mit derselben Kennung wird ersetzt, seine Anmerkungen bleiben) und kann
/// über den Verweis auf die `.scrivi`-Datei „In Scrivi bearbeiten“ anbieten.
///
/// Ein Paket: `<Titel>.pdf`, die Tonspur `klang.wav` und zuletzt `scrivi.json` (Format `scrivi-volti` v1,
/// mit `audio`, `audioHash` und `marks` = mitlaufende Markierung, siehe `VoltiMarks`). Volti liest nur
/// Pakete mit `scrivi.json`, also nie ein halb geschriebenes PDF. Ordner- und Dateinamen nie übersetzen.
class VoltiLink {
  VoltiLink._();

  static const inboxName = 'Volti-Eingang';
  static const packageFile = 'scrivi.json';
  static const audioFile = 'klang.wav';

  /// Am Computer über den gemeinsamen Eingang.
  static bool get available => Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  /// Unter Android gibt es keinen gemeinsamen Ordner: Das Paket wird als ZIP geteilt
  /// (`<Kennung>/…` darin), Volti nimmt es über „Teilen“ entgegen.
  static bool get canShare => Platform.isAndroid;

  /// Das Paket [id] im Eingang [inbox] als ZIP (im selben Ordner); gibt den Pfad zurück.
  static Future<String> zipPackage(Directory inbox, String id, String name) async {
    final archive = Archive();
    final dir = Directory(p.join(inbox.path, id));
    for (final f in dir.listSync().whereType<File>()) {
      if (f.path.endsWith('.neu')) continue;
      final bytes = await f.readAsBytes();
      archive.addFile(ArchiveFile('$id/${p.basename(f.path)}', bytes.length, bytes));
    }
    final zip = File(p.join(inbox.path, '${ScoreFiles.safeName(name, fallback: 'Scrivi')}.volti.zip'));
    await zip.writeAsBytes(ZipEncoder().encode(archive));
    return zip.path;
  }

  static Future<Directory> inbox() async =>
      Directory(p.join((await getApplicationDocumentsDirectory()).path, inboxName));

  /// Neue Kennung für ein Stück (zufällig, 16 Zeichen).
  static String newId() {
    final r = math.Random.secure();
    return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// Ein Stück senden (bzw. die frühere Fassung im Eingang ersetzen, falls Volti sie noch nicht geholt hat).
  /// [into]: anderer Eingang (für Tests).
  static Future<void> send({
    required String id,
    required Uint8List pdf,
    required String title,
    required String source,
    String artist = '',
    String key = '',
    double? tempo,
    int? beats,
    Uint8List? audio,
    String? audioHash,
    List<List<num>>? marks,
    Directory? into,
  }) async {
    final dir = Directory(p.join((into ?? await inbox()).path, id));
    await dir.create(recursive: true);
    // Zuerst die Angaben weg: so liest Volti nichts, solange das neue PDF entsteht
    final json = File(p.join(dir.path, packageFile));
    if (await json.exists()) await json.delete();
    for (final f in dir.listSync().whereType<File>()) {
      if (f.path.toLowerCase().endsWith('.pdf')) await f.delete();
    }
    final name = '${ScoreFiles.safeName(title, fallback: p.basenameWithoutExtension(source))}.pdf';
    await _write(File(p.join(dir.path, name)), pdf);
    // Tonspur: nur neu geschrieben, wenn sie sich geändert hat; liegt die frühere noch da (Volti hat
    // das Paket noch nicht geholt), bleibt sie
    final wav = File(p.join(dir.path, audioFile));
    if (audio != null) await _write(wav, audio);
    final hasAudio = audio != null || (audioHash != null && await wav.exists());
    final data = {
      'format': 'scrivi-volti',
      'version': 1,
      'id': id,
      'title': title,
      if (artist.isNotEmpty) 'artist': artist,
      if (key.isNotEmpty) 'key': key,
      if (tempo != null) 'tempo': tempo.round(),
      'beats': ?beats,
      'pdf': name,
      'source': source,
      if (hasAudio) 'audio': audioFile,
      if (hasAudio) 'audioHash': audioHash,
      'marks': ?marks,
      'sent': DateTime.now().toUtc().toIso8601String(),
    };
    await _write(json, utf8.encode(const JsonEncoder.withIndent('  ').convert(data)));
  }

  /// Erst in eine Zwischendatei, dann umbenennen (nie halbe Dateien).
  static Future<void> _write(File f, List<int> bytes) async {
    final tmp = File('${f.path}.neu');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
  }

  /// Volti starten, falls es installiert ist (Windows); false, wenn es nicht gefunden wurde.
  static Future<bool> openVolti() async {
    if (!Platform.isWindows) return false;
    final local = Platform.environment['LOCALAPPDATA'];
    if (local == null) return false;
    final exe = File(p.join(local, 'Programs', 'Volti', 'Volti.exe'));
    if (!await exe.exists()) return false;
    try {
      await Process.start(exe.path, const [], mode: ProcessStartMode.detached);
      return true;
    } catch (_) {
      return false;
    }
  }
}
