import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scrivi_core/scrivi_core.dart' as core;

import '../../app/theme.dart';

/// Klaviatur zum Antippen: eine Taste schreibt den Ton am Cursor, so wie er im Notensystem steht.
///
/// Mit gedrückter Umschalttaste (oder langem Drücken) kommt der Ton zum Akkord dazu. Die Töne des
/// Schlags unter dem Cursor leuchten kräftig, die übrigen Töne des Takts blass.
class PianoKeys extends StatelessWidget {
  const PianoKeys({super.key, required this.editor, required this.onKey});
  final core.ScoreEditor editor;
  final void Function(int midi, bool addToChord) onKey;

  static const height = 78.0;

  /// Bereich nach dem Schlüssel: vier Oktaven um die Mitte des Notensystems.
  (int, int) _range() {
    final clef = editor.score.tracks[editor.track].bars[editor.cursor.bar].clef;
    return switch (clef) {
      core.Clef.bass => (24, 72), // C1 … C5
      core.Clef.alto || core.Clef.tenor => (36, 84), // C2 … C6
      _ => (48, 96), // C3 … C7
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    final current = <int>{};
    final bar = <int>{};
    final at = editor.cursor.bar;
    final beat = editor.currentBeat;
    for (final n in beat?.notes ?? const <core.Note>[]) {
      current.add(editor.viewMidi(n, at, ottava: beat!.ottava));
    }
    for (final b in editor.beatsOf(at)) {
      for (final n in b.notes) {
        bar.add(editor.viewMidi(n, at, ottava: b.ottava));
      }
    }
    final (lo, hi) = _range();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: c.card,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      height: height,
      child: LayoutBuilder(
        builder: (context, box) {
          final geo = _Keys(box.maxWidth, box.maxHeight, lo, hi);
          void tap(Offset p, {bool chord = false}) {
            final m = geo.hit(p);
            if (m == null) return;
            final shift = HardwareKeyboard.instance.isShiftPressed;
            onKey(m, chord || shift);
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => tap(d.localPosition),
            onLongPressStart: (d) => tap(d.localPosition, chord: true),
            child: CustomPaint(
              size: Size(box.maxWidth, box.maxHeight),
              painter: _KeysPainter(
                geo,
                current: current,
                bar: bar,
                accent: scheme.primary,
                line: c.line,
                muted: c.muted,
              ),
            ),
          );
        },
      ),
    );
  }
}

bool _black(int midi) => const [1, 3, 6, 8, 10].contains(midi % 12);

/// Lage der Tasten: weisse gleich breit, schwarze schmaler und kürzer dazwischen.
class _Keys {
  _Keys(this.width, this.height, this.lo, this.hi) {
    for (var m = lo; m <= hi; m++) {
      if (!_black(m)) whites.add(m);
    }
    whiteW = width / whites.length;
  }
  final double width;
  final double height;
  final int lo;
  final int hi;
  final whites = <int>[];
  late final double whiteW;

  double get blackW => whiteW * 0.6;
  double get blackH => height * 0.6;

  Rect rectOf(int m) {
    if (!_black(m)) {
      final i = whites.indexOf(m);
      return Rect.fromLTWH(i * whiteW, 0, whiteW, height);
    }
    final i = whites.indexOf(m - 1);
    final x = (i + 1) * whiteW - blackW / 2;
    return Rect.fromLTWH(x, 0, blackW, blackH);
  }

  int? hit(Offset p) {
    for (var m = lo; m <= hi; m++) {
      if (_black(m) && rectOf(m).contains(p)) return m;
    }
    for (final m in whites) {
      if (rectOf(m).contains(p)) return m;
    }
    return null;
  }
}

class _KeysPainter extends CustomPainter {
  _KeysPainter(
    this.g, {
    required this.current,
    required this.bar,
    required this.accent,
    required this.line,
    required this.muted,
  });
  final _Keys g;
  final Set<int> current;
  final Set<int> bar;
  final Color accent;
  final Color line;
  final Color muted;

  static const white = Color(0xFFF4F1EA);
  static const black = Color(0xFF1C1C20);

  Color _mark(Color base, int m) {
    if (current.contains(m)) return accent;
    if (bar.contains(m)) return Color.lerp(base, accent, 0.4)!;
    return base;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in g.whites) {
      final r = g.rectOf(m).deflate(0.5);
      final rr = RRect.fromRectAndCorners(
        r,
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      );
      canvas.drawRRect(rr, Paint()..color = _mark(white, m));
      canvas.drawRRect(rr, edge);
      if (m % 12 == 0 && g.whiteW > 14) {
        final tp = TextPainter(
          text: TextSpan(
            text: 'C${m ~/ 12 - 1}',
            style: TextStyle(fontSize: 9.5, color: current.contains(m) ? Colors.white : muted),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(r.center.dx - tp.width / 2, r.bottom - tp.height - 3));
      }
    }
    for (var m = g.lo; m <= g.hi; m++) {
      if (!_black(m)) continue;
      final r = g.rectOf(m);
      canvas.drawRRect(
        RRect.fromRectAndCorners(r, bottomLeft: const Radius.circular(3), bottomRight: const Radius.circular(3)),
        Paint()..color = _mark(black, m),
      );
    }
  }

  @override
  bool shouldRepaint(_KeysPainter old) =>
      old.current.length != current.length ||
      !old.current.containsAll(current) ||
      old.bar.length != bar.length ||
      !old.bar.containsAll(bar) ||
      old.g.width != g.width;
}
