import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:scrivi_core/scrivi_core.dart' as core;

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'track_dialogs.dart' show stringNoteName;

/// Ergebnis: das neue Griffbild (null = wieder wie gerechnet bzw. aus der Datei).
typedef DiagramChoice = ({core.ChordDiagram? diagram});

/// Griffbild eines Akkords von Hand ändern (Doppelklick auf ein Griffbild): Punkte setzen und
/// wegnehmen, über dem Sattel leere Saite (○) oder nicht gespielt (×), oberster Bund, Barré.
Future<DiagramChoice?> askChordDiagram(
  BuildContext context, {
  required String name,
  required core.ChordDiagram? start,
  required List<int> tuning,
}) {
  return showDialog<DiagramChoice>(
    context: context,
    builder: (context) => _DiagramDialog(name: name, start: start, tuning: tuning),
  );
}

class _DiagramDialog extends StatefulWidget {
  const _DiagramDialog({required this.name, required this.start, required this.tuning});
  final String name;
  final core.ChordDiagram? start;
  final List<int> tuning;

  @override
  State<_DiagramDialog> createState() => _DiagramDialogState();
}

/// Masse des Gitters im Fenster (Bildpunkte).
const _stringGap = 38.0, _fretGap = 42.0, _markRow = 34.0, _side = 46.0, _namesRow = 26.0;
const _rows = 5;

class _DiagramDialogState extends State<_DiagramDialog> {
  late final int n = widget.tuning.length;
  late List<int> frets;
  late int base;
  late bool barre;

  @override
  void initState() {
    super.initState();
    final d = widget.start;
    frets = d != null && d.frets.length == n ? [...d.frets] : List.filled(n, 0);
    final pressed = frets.where((f) => f > 0);
    final maxF = pressed.isEmpty ? 0 : pressed.reduce(math.max);
    final minF = pressed.isEmpty ? 1 : pressed.reduce(math.min);
    base = d != null && d.edited && d.baseFret >= 1 ? d.baseFret : (maxF <= _rows ? 1 : minF);
    barre = d != null && d.barres.isNotEmpty;
  }

  /// Barré über dem tiefsten gegriffenen Bund: von der ersten Saite mit diesem Bund bis zur höchsten,
  /// wenn alle Saiten dazwischen gespielt werden (sonst bis zur letzten mit diesem Bund).
  core.ChordBarre? get _barre {
    if (!barre) return null;
    final pressed = frets.where((f) => f > 0);
    if (pressed.isEmpty) return null;
    final f = pressed.reduce(math.min);
    final from = frets.indexOf(f);
    var to = frets.lastIndexOf(f);
    if (frets.sublist(from).every((x) => x >= f)) to = n - 1;
    if (to <= from) return null;
    return core.ChordBarre(fret: f, from: from, to: to);
  }

  core.ChordDiagram get _result {
    final b = _barre;
    return core.ChordDiagram(stringCount: n, baseFret: base, frets: [...frets], barres: [?b], edited: true);
  }

  void _tap(Offset p) {
    final s = ((p.dx - _side) / _stringGap).round();
    if (s < 0 || s >= n || (p.dx - _side - s * _stringGap).abs() > _stringGap / 2) return;
    final y = p.dy - _markRow;
    setState(() {
      if (y < 0) {
        // Über dem Sattel: nicht gespielt ↔ leer (ein Punkt wird zu ×)
        frets[s] = frets[s] < 0 ? 0 : -1;
      } else {
        final row = (y / _fretGap).floor();
        if (row >= _rows) return;
        final f = base + row;
        frets[s] = frets[s] == f ? 0 : f;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    final w = _side * 2 + (n - 1) * _stringGap;
    final h = _markRow + _rows * _fretGap + _namesRow;
    final names = [for (final m in widget.tuning) stringNoteName(m)];
    return AlertDialog(
      title: Text(tr('Griffbild ${widget.name}', 'Chord diagram ${widget.name}')),
      content: SizedBox(
        width: math.max(w, 300),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                'Punkt antippen: setzen oder wegnehmen. Über dem Sattel: ○ leer oder × nicht gespielt.',
                'Tap a spot to set or remove a dot. Above the nut: ○ open or × not played.',
              ),
              style: TextStyle(fontSize: 12.5, color: c.muted),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: GestureDetector(
                onTapUp: (d) => _tap(d.localPosition),
                child: CustomPaint(size: Size(w, h), painter: _GridPainter(frets, base, _barre, names)),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(tr('Oberster Bund', 'Top fret'), style: TextStyle(fontSize: 13, color: c.muted)),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: tr('Tiefer am Hals', 'Lower'),
                  onPressed: base > 1 ? () => setState(() => base--) : null,
                  icon: const Icon(Icons.remove_rounded, size: 18),
                ),
                SizedBox(
                  width: 70,
                  child: Text(
                    base == 1 ? tr('Sattel', 'Nut') : '$base',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: tr('Höher am Hals', 'Higher'),
                  onPressed: base < 20 ? () => setState(() => base++) : null,
                  icon: const Icon(Icons.add_rounded, size: 18),
                ),
              ],
            ),
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(tr('Barré über dem tiefsten Bund', 'Barre across the lowest fret')),
              value: barre,
              onChanged: (v) => setState(() => barre = v ?? false),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => frets = List.filled(n, 0)),
                icon: const Icon(Icons.clear_all_rounded, size: 18),
                label: Text(tr('Alle Punkte weg', 'Clear all dots')),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, (diagram: null)),
          child: Text(tr('Wie vorgegeben', 'Default')),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Abbrechen', 'Cancel'))),
        FilledButton(
          onPressed: () => Navigator.pop(context, (diagram: _result)),
          child: Text(tr('Übernehmen', 'Apply')),
        ),
      ],
    );
  }
}

/// Zeichnet das Gitter wie auf dem Blatt, nur gross: Saiten senkrecht (tiefste links).
class _GridPainter extends CustomPainter {
  _GridPainter(this.frets, this.base, this.barre, this.names);
  final List<int> frets;
  final int base;
  final core.ChordBarre? barre;
  final List<String> names;

  @override
  void paint(Canvas canvas, Size size) {
    const ink = Color(0xFF111111);
    final n = frets.length;
    final line = Paint()
      ..color = ink
      ..strokeWidth = 1.6;
    final right = _side + (n - 1) * _stringGap;
    final bottom = _markRow + _rows * _fretGap;
    // Zarte Felder, damit man sieht, wo man tippen kann
    final cell = Paint()..color = const Color(0xFFF1EEFA);
    for (var r = 0; r < _rows; r++) {
      for (var s = 0; s < n; s++) {
        canvas.drawCircle(Offset(_side + s * _stringGap, _markRow + (r + 0.5) * _fretGap), 13, cell);
      }
    }
    for (var s = 0; s < n; s++) {
      final x = _side + s * _stringGap;
      canvas.drawLine(Offset(x, _markRow), Offset(x, bottom), line);
    }
    for (var r = 0; r <= _rows; r++) {
      final y = _markRow + r * _fretGap;
      canvas.drawLine(Offset(_side - 0.8, y), Offset(right + 0.8, y), line);
    }
    if (base == 1) {
      canvas.drawRect(Rect.fromLTRB(_side - 0.8, _markRow - 6, right + 0.8, _markRow), Paint()..color = ink);
    } else {
      _text(canvas, '${base}fr', Offset(right + 8, _markRow + _fretGap * 0.5 - 8), 14);
    }
    final b = barre;
    if (b != null && b.fret >= base && b.fret < base + _rows) {
      final y = _markRow + (b.fret - base + 0.5) * _fretGap;
      canvas.drawLine(
        Offset(_side + b.from * _stringGap, y),
        Offset(_side + b.to * _stringGap, y),
        Paint()
          ..color = ink
          ..strokeWidth = 24
          ..strokeCap = StrokeCap.round,
      );
    }
    for (var s = 0; s < n; s++) {
      final x = _side + s * _stringGap;
      final f = frets[s];
      final my = _markRow - 17;
      if (f < 0) {
        const r = 7.0;
        final p = Paint()
          ..color = ink
          ..strokeWidth = 2.2;
        canvas.drawLine(Offset(x - r, my - r), Offset(x + r, my + r), p);
        canvas.drawLine(Offset(x - r, my + r), Offset(x + r, my - r), p);
      } else if (f == 0) {
        canvas.drawCircle(
          Offset(x, my),
          7.5,
          Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      } else if (f >= base && f < base + _rows) {
        canvas.drawCircle(Offset(x, _markRow + (f - base + 0.5) * _fretGap), 12, Paint()..color = ink);
      }
      if (s < names.length) _text(canvas, names[s], Offset(x, bottom + 6), 13, center: true, muted: true);
    }
    // Gegriffen, aber ausserhalb des gezeigten Bereichs: Bund klein unten angeben
    for (var s = 0; s < n; s++) {
      final f = frets[s];
      if (f > 0 && (f < base || f >= base + _rows)) {
        _text(canvas, '$f', Offset(_side + s * _stringGap, _markRow + _rows * _fretGap - 18), 11, center: true);
      }
    }
  }

  void _text(Canvas canvas, String t, Offset at, double size, {bool center = false, bool muted = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(fontSize: size, color: muted ? const Color(0xFF777777) : const Color(0xFF111111)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center ? at - Offset(tp.width / 2, 0) : at);
    tp.dispose();
  }

  @override
  bool shouldRepaint(_GridPainter old) => true;
}
