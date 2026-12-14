import 'package:flutter/material.dart';
import 'package:scrivi_core/scrivi_core.dart' as core;

import '../../app/l10n.dart';
import '../../app/theme.dart';

/// Layout-Modus: Elemente ausserhalb der Notenlinien (Titel, Akkorde, Texte, Dynamik,
/// Formteile, Tempo …) antippen und ziehen. Jedes hängt an einem Anker; angezeigt wird der
/// Abstand dazu waagrecht und senkrecht.
class LayoutControl {
  LayoutControl({
    required this.selected,
    required this.onNudge,
    this.onNudgeLive,
    this.onLineGap,
    this.onLineGapLive,
    this.onFillPages,
    this.onResetLines,
    this.lineGap,
    this.fillPages,
    this.onToggleHidden,
    this.isHidden,
  });

  /// Element aus- bzw. einblenden (am Bildschirm grau, beim Drucken weg) und den Stand abfragen.
  final void Function(core.LayoutRef ref)? onToggleHidden;
  final bool Function(core.LayoutRef ref)? isHidden;

  /// Lässt sich das Element ausblenden? (Zeilen nicht.)
  static bool canHide(core.LayoutRef ref) => ref.key != 'system';

  /// Alle Zeilen gewählt (Strg+A): Ziehen an einer Zeile ändert den Abstand zwischen allen Zeilen.
  final allLines = ValueNotifier<bool>(false);

  /// Abstand zwischen allen Zeilen um so viele sp ändern.
  final void Function(double delta)? onLineGap;

  /// Zeilen gleichmässig über jede volle Seite verteilen (ein/aus).
  final void Function(bool on)? onFillPages;

  /// Abstände zurücksetzen (gleicher Abstand, einzeln verschobene Zeilen zurück).
  final VoidCallback? onResetLines;

  /// Jetziger Abstand zwischen den Zeilen (sp) und ob die Seiten gefüllt werden.
  final double Function()? lineGap;
  final bool Function()? fillPages;

  /// Gewähltes Element (null = keines).
  final ValueNotifier<core.LayoutRef?> selected;

  /// Verschiebung übernehmen (ein Schritt zum Rückgängigmachen).
  final void Function(core.LayoutRef ref, core.Nudge n) onNudge;

  /// Vorschau beim Ziehen: Verschiebung bzw. Abstand aller Zeilen (sp) sofort setzen, damit
  /// das Notenblatt mitgeht. [first] = erster Schritt eines Zugs; alles Weitere gehört zum
  /// selben Rückgängig-Schritt.
  final void Function(core.LayoutRef ref, core.Nudge n, bool first)? onNudgeLive;
  final void Function(double gap, bool first)? onLineGapLive;

  /// Laufendes Ziehen: so weit (in sp) gegenüber dem zuletzt gesetzten Stand (mit Vorschau
  /// nur der kleine Rest, der noch nicht auf dem Notenblatt ist).
  final drag = ValueNotifier<Offset>(Offset.zero);
}

/// Millimeter auf dem Papier (1 sp = 1,75 mm), mit Komma auf Deutsch.
String layoutMm(double sp, [double spaceMm = 1.75]) {
  final t = (sp.abs() * spaceMm).toStringAsFixed(1);
  return '${L10n.isEnglish ? t : t.replaceAll('.', ',')} mm';
}

/// Anfasser auf einer Seite: alle Elemente fein umrandet, das gewählte mit Anker und Massen.
class LayoutPainter extends CustomPainter {
  LayoutPainter(this.page, this.control)
    : super(repaint: Listenable.merge([control.selected, control.drag, control.allLines]));
  final core.PageDisplay page;
  final LayoutControl control;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / page.width;
    const color = ScriviColors.selection;
    final faint = Paint()
      ..color = color.withAlpha(90)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final sel = control.selected.value;
    final all = control.allLines.value;
    for (final h in page.handles.where((h) => !h.hotspot)) {
      if (h.ref == sel) continue;
      final r = Rect.fromLTRB(h.left * k - 2, h.top * k - 2, h.right * k + 2, h.bottom * k + 2);
      if (all && h.ref.key == 'system') {
        // Alle Zeilen gewählt: jede Zeile kräftig umrandet
        canvas.drawRect(r, Paint()..color = color.withAlpha(40));
        canvas.drawRect(
          r,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      } else {
        canvas.drawRect(r, faint);
      }
    }
    if (sel == null) return;
    final d = control.drag.value;
    for (final h in page.handles.where((h) => h.ref == sel)) {
      final r = Rect.fromLTRB(
        (h.left + d.dx) * k - 2,
        (h.top + d.dy) * k - 2,
        (h.right + d.dx) * k + 2,
        (h.bottom + d.dy) * k + 2,
      );
      canvas.drawRect(r, Paint()..color = color.withAlpha(30));
      canvas.drawRect(
        r,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      // Anfasser an den Ecken
      for (final c in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
        canvas.drawRect(Rect.fromCenter(center: c, width: 6, height: 6), Paint()..color = color);
      }
      final ax = h.anchorX * k, ay = h.anchorY * k;
      final rx = (h.refX + d.dx) * k, ry = (h.refY + d.dy) * k;
      final line = Paint()
        ..color = color
        ..strokeWidth = 1.2;
      // Anker: kleiner Kreis mit Kreuz
      canvas.drawCircle(Offset(ax, ay), 4, Paint()..color = color);
      canvas.drawCircle(
        Offset(ax, ay),
        7,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      // Masslinien: waagrecht auf Höhe des Ankers, senkrecht beim Element
      if ((rx - ax).abs() > 0.5) {
        canvas.drawLine(Offset(ax, ay), Offset(rx, ay), line);
        _tick(canvas, Offset(rx, ay), vertical: true, paint: line);
        _label(canvas, Offset((ax + rx) / 2, ay + 10), '↔ ${layoutMm((rx - ax) / k, page.spaceMm)}');
      }
      if ((ry - ay).abs() > 0.5) {
        canvas.drawLine(Offset(rx, ay), Offset(rx, ry), line);
        _tick(canvas, Offset(rx, ry), vertical: false, paint: line);
        _label(canvas, Offset(rx + 8, (ay + ry) / 2), '↕ ${layoutMm((ry - ay) / k, page.spaceMm)}', left: true);
      }
    }
  }

  void _tick(Canvas canvas, Offset p, {required bool vertical, required Paint paint}) {
    if (vertical) {
      canvas.drawLine(p.translate(0, -4), p.translate(0, 4), paint);
    } else {
      canvas.drawLine(p.translate(-4, 0), p.translate(4, 0), paint);
    }
  }

  void _label(Canvas canvas, Offset at, String text, {bool left = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final w = tp.width + 8, h = tp.height + 3;
    final x = left ? at.dx : at.dx - w / 2;
    final y = at.dy - h / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(4)),
      Paint()..color = ScriviColors.selection,
    );
    tp.paint(canvas, Offset(x + 4, y + 1.5));
  }

  @override
  bool shouldRepaint(LayoutPainter old) => old.page != page;
}

/// Leiste oben im Layout-Modus: was gewählt ist, Abstände, zurück an den Platz.
class LayoutBar extends StatelessWidget {
  const LayoutBar({
    super.key,
    required this.handle,
    required this.onReset,
    required this.onResetAll,
    required this.onDone,
    this.drag = Offset.zero,
    this.onPageSetup,
    this.spaceMm = 1.75,
    this.allLines,
    this.viewName,
    this.hidden,
    this.onToggleHidden,
  });

  /// Gewähltes Element ausgeblendet? (null = lässt sich nicht ausblenden.)
  final bool? hidden;
  final VoidCallback? onToggleHidden;

  /// Gestaltete Ansicht („Partitur“, „Stimme: Gitarre“), null = nur eine Spur.
  final String? viewName;

  /// Alle Zeilen gewählt (sonst null).
  final LayoutControl? allLines;

  final VoidCallback? onPageSetup;

  /// Linienabstand in mm (für die Anzeige der Abstände).
  final double spaceMm;
  final core.LayoutHandle? handle;

  /// Laufendes Ziehen (sp): die Abstände werden schon während des Ziehens angezeigt.
  final Offset drag;
  final VoidCallback onReset;
  final VoidCallback onResetAll;
  final VoidCallback onDone;

  /// Alle Zeilen: Abstand kleiner/grösser, gleichmässig verteilen, zurücksetzen.
  List<Widget> _allLines(BuildContext context, LayoutControl l) {
    final style = TextStyle(fontSize: 13, color: context.scrivi.muted);
    final gap = l.lineGap?.call() ?? 3.0;
    final fill = l.fillPages?.call() ?? false;
    return [
      Text(tr('Alle Zeilen', 'All lines'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      const SizedBox(width: 10),
      Text(tr('Abstand', 'Spacing'), style: style),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: tr('Weniger Abstand', 'Less spacing'),
        onPressed: () => l.onLineGap?.call(-0.5),
        icon: const Icon(Icons.remove_rounded, size: 18),
      ),
      Text(layoutMm(gap, spaceMm), style: style),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: tr('Mehr Abstand', 'More spacing'),
        onPressed: () => l.onLineGap?.call(0.5),
        icon: const Icon(Icons.add_rounded, size: 18),
      ),
      const SizedBox(width: 6),
      FilterChip(
        label: Text(tr('Seiten füllen', 'Fill pages')),
        tooltip: tr(
          'Zeilen gleichmässig verteilen, bis jede volle Seite unten reicht',
          'Spread the lines evenly until each full page reaches the bottom',
        ),
        selected: fill,
        onSelected: (v) => l.onFillPages?.call(v),
      ),
      const SizedBox(width: 6),
      TextButton(onPressed: l.onResetLines, child: Text(tr('Zurücksetzen', 'Reset'))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    final scheme = Theme.of(context).colorScheme;
    final h = handle;
    final style = TextStyle(fontSize: 13, color: c.muted);
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.line),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.open_with_rounded, size: 18, color: scheme.primary),
            const SizedBox(width: 10),
            if (viewName != null) ...[
              Text(
                viewName!,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.primary),
              ),
              const SizedBox(width: 12),
            ],
            if (allLines != null)
              ..._allLines(context, allLines!)
            else if (h == null)
              Text(
                tr(
                  'Element antippen und ziehen · Pfeiltasten schieben fein · Strg+A alle Zeilen',
                  'Tap an element and drag · arrow keys nudge · Ctrl+A all lines',
                ),
                style: style,
              )
            else ...[
              Text(h.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(width: 14),
              Text(
                '↔ ${layoutMm(h.refX + drag.dx - h.anchorX, spaceMm)}   ↕ ${layoutMm(h.refY + drag.dy - h.anchorY, spaceMm)}',
                style: style,
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: h.dx == 0 && h.dy == 0 ? null : onReset,
                icon: const Icon(Icons.undo_rounded, size: 16),
                label: Text(tr('Zurück an den Platz', 'Back to its place')),
              ),
              if (hidden != null)
                TextButton.icon(
                  onPressed: onToggleHidden,
                  icon: Icon(hidden! ? Icons.visibility_rounded : Icons.visibility_off_outlined, size: 16),
                  label: Text(hidden! ? tr('Einblenden', 'Show') : tr('Ausblenden (H)', 'Hide (H)')),
                ),
            ],
            if (h == null && allLines == null) ...[
              TextButton.icon(
                onPressed: onPageSetup,
                icon: const Icon(Icons.description_outlined, size: 16),
                label: Text(tr('Seite einrichten …', 'Page setup …')),
              ),
              TextButton(onPressed: onResetAll, child: Text(tr('Alles zurücksetzen …', 'Reset everything …'))),
            ],
            const SizedBox(width: 4),
            FilledButton(onPressed: onDone, child: Text(tr('Fertig', 'Done'))),
          ],
        ),
      ),
    );
  }
}
