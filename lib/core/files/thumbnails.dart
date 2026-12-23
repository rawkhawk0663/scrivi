import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:scrivi_core/scrivi_core.dart';

import '../../app/error_log.dart';
import '../../features/score/score_painter.dart';
import 'recent_files.dart';
import 'score_files.dart';

/// Vorschaubilder für „Zuletzt geöffnet“: der obere Teil der ersten Seite als
/// PNG im Ordner [dir]. Werden einzeln nacheinander erzeugt, damit die
/// Startseite flüssig bleibt.
class Thumbnails {
  Thumbnails(this.dir);

  final String dir;

  /// Anteil der ersten Seite, der gezeigt wird (Titel und erste Zeilen).
  static const crop = 0.5;
  static const width = 420;

  /// Stand des Notensatzes: erhöhen, wenn die Noten anders aussehen, damit die
  /// Vorschaubilder neu entstehen.
  static const style = 14;

  final _jobs = <String, Future<File?>>{};
  Future<void> _queue = Future.value();

  String _keyFor(RecentEntry piece) {
    final safe = '${piece.path.hashCode.toRadixString(16)}-${piece.fileName}'.replaceAll(RegExp(r'[^\w\-. ]'), '_');
    return '$safe-${piece.size}-${piece.modified.millisecondsSinceEpoch}-v$style.png';
  }

  Future<File?> forPiece(RecentEntry piece) {
    final key = _keyFor(piece);
    return _jobs.putIfAbsent(key, () {
      final done = _queue.then((_) => _make(piece, key));
      _queue = done.then((_) {}, onError: (_) {});
      return done;
    });
  }

  Future<File?> _make(RecentEntry piece, String key) async {
    final file = File(p.join(dir, key));
    try {
      if (await file.exists()) return file;
      await Directory(dir).create(recursive: true);
      final score = await ScoreFiles.load(piece.path);
      final layout = Engraver(score, measurer: FlutterTextMeasurer()).layout();
      final page = layout.pages.first;
      final picture = PagePictures.record(page);
      final s = width / page.width;
      final h = (page.height * crop * s).round();
      final rec = ui.PictureRecorder();
      final canvas = ui.Canvas(rec);
      canvas.scale(s);
      canvas.drawPicture(picture);
      final image = await rec.endRecording().toImage(width, h);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (data == null) return null;
      final tmp = File('${file.path}.neu');
      await tmp.writeAsBytes(data.buffer.asUint8List(), flush: true);
      await tmp.rename(file.path);
      return file;
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Vorschaubild: ${piece.fileName}');
      return null;
    }
  }
}

/// Erste Notenzeile der Beispiele (Startseite), nur im Speicher.
class ExamplePreviews {
  ExamplePreviews._();

  static final _cache = <String, Future<ui.Image?>>{};

  /// Breite des Bilds in Bildpunkten.
  static const width = 640;

  static Future<ui.Image?> firstLine(String asset) => _cache.putIfAbsent(asset, () => _make(asset));

  static Future<ui.Image?> _make(String asset) async {
    try {
      final data = await rootBundle.load('assets/examples/$asset');
      final score = GpReader.read(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      final page = Engraver(score, measurer: FlutterTextMeasurer()).layout().pages.first;
      if (page.systems.isEmpty) return null;
      final sys = page.systems.first;
      // Anfang der Zeile (Schlüssel und erste Takte), etwa im Seitenverhältnis der Karte
      final top = sys.top - 1.0, bottom = sys.bottom + 1.0;
      final left = page.width * 0.05;
      final right = math.min(page.width * 0.95, left + (bottom - top) * 2.9);
      final s = width / (right - left);
      final h = ((bottom - top) * s).round();
      final picture = PagePictures.record(page);
      final rec = ui.PictureRecorder();
      final canvas = ui.Canvas(rec);
      canvas.scale(s);
      canvas.translate(-left, -top);
      canvas.drawPicture(picture);
      final image = await rec.endRecording().toImage(width, h);
      picture.dispose();
      return image;
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Beispiel-Vorschau: $asset');
      return null;
    }
  }
}
