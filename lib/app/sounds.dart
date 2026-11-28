import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:scrivi_core/scrivi_core.dart' as core;

import 'error_log.dart';

/// Die mitgelieferte Klangsammlung (`assets/sounds/scrivi.sf2`): aufgenommene
/// Gitarren und Bässe (FreePats) und alle übrigen Instrumente samt
/// Schlagzeug (FluidR3). Wird beim ersten Abspielen geladen und gemerkt.
/// Fehlt sie, klingt Scrivi wie bisher mit gerechneten Tönen.
///
/// Dazu kann eine **eigene Klangsammlung** (SF2-Datei) kommen: Sie liegt über der
/// mitgelieferten, was sie hat, klingt von dort, alles andere wie bisher.
class Sounds {
  Sounds._();

  static const asset = 'assets/sounds/scrivi.sf2';

  /// Pfad der eigenen Klangsammlung (null = keine), gesetzt aus den Geräte-Einstellungen.
  static String? _custom;
  static String? get customPath => _custom;

  /// Name der eigenen Sammlung (Dateiname ohne Endung) oder null.
  static String? get customName => _custom == null ? null : p.basenameWithoutExtension(_custom!);

  static Future<List<Uint8List>>? _layers;
  static core.SoundFont? _font;

  /// Für Zwischenspeicher: ändert sich, wenn eine andere eigene Sammlung gilt.
  static String get key => _custom ?? '';

  static void setCustom(String? path) {
    if (path == _custom) return;
    _custom = path;
    _layers = null;
    _font = null;
  }

  /// Die Dateien übereinander (mitgeliefert zuerst, dann die eigene), zum Weitergeben an das
  /// Rechnen im Hintergrund (`core.SoundFont.parseLayers`).
  static Future<List<Uint8List>> layers() => _layers ??= _load();

  /// Gelesen (für einzelne Töne beim Schreiben).
  static Future<core.SoundFont?> font() async {
    if (_font != null) return _font;
    final l = await layers();
    if (l.isEmpty) return null;
    try {
      return _font = core.SoundFont.parseLayers(l);
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Klangsammlung lesen');
      return null;
    }
  }

  static Future<List<Uint8List>> _load() async {
    final out = <Uint8List>[];
    try {
      final d = await rootBundle.load(asset);
      out.add(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Klangsammlung laden');
    }
    final c = _custom;
    if (c != null) {
      try {
        out.add(await File(c).readAsBytes());
      } catch (e, st) {
        ErrorLog.record(e, st, where: 'Eigene Klangsammlung laden');
      }
    }
    return out;
  }

  /// Prüft, ob eine Datei eine brauchbare Klangsammlung ist; gibt die Zahl der Klänge zurück (0 = nicht lesbar).
  static Future<int> check(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      return core.SoundFont.parse(bytes).presets.length;
    } catch (_) {
      return 0;
    }
  }
}
