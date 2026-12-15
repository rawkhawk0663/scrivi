import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:scrivi_core/scrivi_core.dart' as core;

import '../../app/l10n.dart';
import '../../app/theme.dart';

/// Name einer Textart in der Oberfläche.
String textKindName(String kind) => switch (kind) {
  'title' => tr('Titel', 'Title'),
  'subtitle' => tr('Untertitel', 'Subtitle'),
  'artist' => tr('Interpret', 'Artist'),
  'album' => tr('Album', 'Album'),
  'credits' => tr('Text und Musik', 'Words and music'),
  'tabber' => tr('Transkription', 'Transcriber'),
  'instructions' => tr('Anleitungen', 'Instructions'),
  'copyright' => tr('Copyright', 'Copyright'),
  'part' => tr('Instrument oben links', 'Instrument top left'),
  'trackNames' => tr('Instrumente in der Partitur', 'Instruments in the full score'),
  'section' => tr('Formteile', 'Sections'),
  'tempo' => tr('Tempo', 'Tempo'),
  'chord' => tr('Akkorde', 'Chords'),
  'diagramName' => tr('Namen der Griffbilder oben', 'Names of the diagrams at the top'),
  'lyrics' => tr('Liedtext', 'Lyrics'),
  'text' => tr('Freier Text', 'Free text'),
  'directions' => tr('Spielanweisungen (D.C., Fine, Swing)', 'Directions (D.C., Fine, swing)'),
  'setup' => tr('Kapo und Stimmung', 'Capo and tuning'),
  'technique' => tr('Spieltechniken (P.M., let ring …)', 'Techniques (P.M., let ring …)'),
  'volta' => tr('Häuser (1. 2.)', 'Endings (1. 2.)'),
  'tuning' => tr('Saitennamen', 'String names'),
  'barNumber' => tr('Taktnummern', 'Bar numbers'),
  'pageNumber' => tr('Seitenzahlen', 'Page numbers'),
  _ => kind,
};

/// Textarten in Gruppen, wie sie auf der Seite „Texte“ stehen.
List<(String, List<String>)> get _kindGroups => [
  (
    tr('Kopf und Fuss', 'Header and footer'),
    ['title', 'subtitle', 'artist', 'album', 'credits', 'tabber', 'instructions', 'part', 'copyright', 'pageNumber'],
  ),
  (
    tr('Bei den Noten', 'With the notes'),
    ['chord', 'lyrics', 'text', 'section', 'tempo', 'directions', 'technique', 'volta', 'barNumber'],
  ),
  (tr('Gitarre und Partitur', 'Guitar and full score'), ['diagramName', 'setup', 'tuning', 'trackNames']),
];

String _ptText(double pt) {
  final r = (pt * 2).round() / 2;
  final t = r == r.roundToDouble() ? r.round().toString() : r.toStringAsFixed(1);
  return L10n.isEnglish ? t : t.replaceAll('.', ',');
}

double? _parsePt(String s) {
  final v = double.tryParse(s.replaceAll(',', '.').replaceAll('pt', '').trim());
  if (v == null) return null;
  return v.clamp(core.TextLook.minPt, core.TextLook.maxPt).toDouble();
}

/// Grösse in Punkt (− Feld +), fett, kursiv, unterstrichen und Zurücksetzen.
class LookControls extends StatelessWidget {
  const LookControls({super.key, required this.pt, required this.style, required this.look, required this.onChanged});

  /// Grösse, wie sie gerade auf dem Blatt steht.
  final double pt;
  final core.TextStyleSp style;

  /// Eigene Angaben (leer = wie vorgegeben).
  final core.TextLook look;
  final ValueChanged<core.TextLook> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget toggle(IconData icon, String tip, bool on, core.TextLook Function() next) => SizedBox(
      width: 30,
      height: 30,
      child: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 18,
        tooltip: tip,
        isSelected: on,
        style: IconButton.styleFrom(
          backgroundColor: on ? scheme.primaryContainer : null,
          foregroundColor: on ? scheme.onPrimaryContainer : null,
        ),
        onPressed: () => onChanged(next()),
        icon: Icon(icon),
      ),
    );
    final r = (pt * 2).round() / 2;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 28,
          child: IconButton(
            padding: EdgeInsets.zero,
            iconSize: 16,
            tooltip: tr('Kleiner', 'Smaller'),
            onPressed: r > core.TextLook.minPt
                ? () => onChanged(look.copyWith(pt: math.max(core.TextLook.minPt, r - 0.5)))
                : null,
            icon: const Icon(Icons.remove_rounded),
          ),
        ),
        _PtField(
          pt: pt,
          onPt: (v) => onChanged(look.copyWith(pt: v)),
        ),
        SizedBox(
          width: 28,
          child: IconButton(
            padding: EdgeInsets.zero,
            iconSize: 16,
            tooltip: tr('Grösser', 'Larger'),
            onPressed: r < core.TextLook.maxPt
                ? () => onChanged(look.copyWith(pt: math.min(core.TextLook.maxPt, r + 0.5)))
                : null,
            icon: const Icon(Icons.add_rounded),
          ),
        ),
        const SizedBox(width: 4),
        toggle(Icons.format_bold_rounded, tr('Fett', 'Bold'), style.bold, () => look.copyWith(bold: !style.bold)),
        toggle(
          Icons.format_italic_rounded,
          tr('Kursiv', 'Italic'),
          style.italic,
          () => look.copyWith(italic: !style.italic),
        ),
        toggle(
          Icons.format_underlined_rounded,
          tr('Unterstrichen', 'Underlined'),
          style.underline,
          () => look.copyWith(underline: !style.underline),
        ),
        SizedBox(
          width: 30,
          child: look.isEmpty
              ? null
              : IconButton(
                  padding: EdgeInsets.zero,
                  iconSize: 17,
                  tooltip: tr('Wie vorgegeben', 'As given'),
                  onPressed: () => onChanged(core.TextLook.none),
                  icon: const Icon(Icons.restart_alt_rounded),
                ),
        ),
      ],
    );
  }
}

/// Grösse in Punkt zum Eintippen (Enter oder Wegklicken übernimmt).
class _PtField extends StatefulWidget {
  const _PtField({required this.pt, required this.onPt});
  final double pt;
  final ValueChanged<double> onPt;

  @override
  State<_PtField> createState() => _PtFieldState();
}

class _PtFieldState extends State<_PtField> {
  late final _ctrl = TextEditingController(text: _ptText(widget.pt));
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(_PtField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _ctrl.text != _ptText(widget.pt)) _ctrl.text = _ptText(widget.pt);
  }

  void _commit() {
    final v = _parsePt(_ctrl.text);
    if (v == null || (v - widget.pt).abs() < 0.01) {
      _ctrl.text = _ptText(widget.pt);
      return;
    }
    widget.onPt(v);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 62,
    child: TextField(
      controller: _ctrl,
      focusNode: _focus,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 13),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(
        isDense: true,
        suffixText: 'pt',
        contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        border: OutlineInputBorder(),
      ),
      onSubmitted: (_) => _commit(),
    ),
  );
}

/// Seite „Texte“: alle Textarten mit Grösse in Punkt, fett, kursiv und unterstrichen. Rechts am Rand,
/// jede Änderung erscheint sofort auf dem Blatt; alles zusammen ist ein Schritt zum Rückgängigmachen.
Future<void> showTextStyles(
  BuildContext context, {
  required core.ScoreEditor editor,
  required void Function(void Function(core.ScoreEditor e) op) apply,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Schliessen', 'Close'),
    barrierColor: Colors.transparent,
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 64, 12, 12),
        child: _TextStylesPanel(editor: editor, apply: apply),
      ),
    ),
  );
}

class _TextStylesPanel extends StatefulWidget {
  const _TextStylesPanel({required this.editor, required this.apply});
  final core.ScoreEditor editor;
  final void Function(void Function(core.ScoreEditor e) op) apply;

  @override
  State<_TextStylesPanel> createState() => _TextStylesPanelState();
}

class _TextStylesPanelState extends State<_TextStylesPanel> {
  bool _changed = false;

  void _run(void Function(core.ScoreEditor e, bool join) op) {
    final join = _changed;
    widget.apply((e) => op(e, join));
    _changed = true;
    setState(() {});
  }

  bool get _anyElementLooks {
    final s = widget.editor.score;
    return s.masterBars.any((m) => m.looks.isNotEmpty) ||
        s.tracks.any((t) => t.bars.any((b) => b.voices.any((v) => v.beats.any((x) => x.looks.isNotEmpty))));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    final scheme = Theme.of(context).colorScheme;
    final ps = widget.editor.score.pageSetup;
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      child: Text(
        t.toUpperCase(),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.8, color: c.muted),
      ),
    );
    return Material(
      color: c.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.line),
      ),
      child: SizedBox(
        width: 470,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 8, 0),
              child: Row(
                children: [
                  Icon(Icons.text_fields_rounded, size: 20, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(tr('Texte', 'Text'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    tooltip: tr('Schliessen', 'Close'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 0),
              child: Text(
                tr(
                  'Grösse in Punkt, fett, kursiv und unterstrichen für jede Art von Text. Einzelne Texte ändert man mit Doppelklick auf dem Blatt.',
                  'Size in points, bold, italic and underlined for every kind of text. Double-click a text on the sheet to change just that one.',
                ),
                style: TextStyle(fontSize: 12.5, color: c.muted),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(18, 0, 12, 8),
                children: [
                  for (final (title, kinds) in _kindGroups) ...[
                    label(title),
                    for (final k in kinds)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 1),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                textKindName(k),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: ps.lookOf(k).isEmpty ? c.muted : scheme.onSurface,
                                  fontWeight: ps.lookOf(k).isEmpty ? FontWeight.w400 : FontWeight.w600,
                                ),
                              ),
                            ),
                            LookControls(
                              pt: ps.ptOf(k),
                              style: ps.styleOf(k),
                              look: ps.lookOf(k),
                              onChanged: (l) => _run((e, join) => e.setTextLook(k, l, joinUndo: join)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: ps.textLooks.isEmpty
                        ? null
                        : () => _run((e, join) {
                            var s = e.score.pageSetup;
                            for (final k in core.textKinds) {
                              s = s.withLook(k.key, core.TextLook.none);
                            }
                            e.setPageSetup(s, joinUndo: join);
                          }),
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                    label: Text(tr('Alle wie vorgegeben', 'All as given')),
                  ),
                  TextButton.icon(
                    onPressed: _anyElementLooks ? () => _run((e, _) => e.clearElementLooks()) : null,
                    icon: const Icon(Icons.format_clear_rounded, size: 18),
                    label: Text(tr('Einzelne Texte zurücksetzen', 'Reset single texts')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Doppelklick auf einen Text auf dem Blatt: Text ändern und sein Aussehen (nur dieser Text oder
/// alle dieser Art). [at] = Stelle auf dem Bildschirm. [onMore]: alle Angaben zum Stück.
Future<void> showTextEdit(
  BuildContext context, {
  required Offset at,
  required core.ScoreEditor editor,
  required core.LayoutRef ref,
  required void Function(void Function(core.ScoreEditor e) op) apply,
  VoidCallback? onMore,
}) {
  final size = MediaQuery.sizeOf(context);
  const w = 380.0;
  final left = (at.dx - w / 2).clamp(8.0, math.max(8.0, size.width - w - 8)).toDouble();
  final below = at.dy + 24;
  final top = below + 260 < size.height ? below : math.max(8.0, at.dy - 290);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: tr('Schliessen', 'Close'),
    barrierColor: Colors.transparent,
    pageBuilder: (context, _, _) => Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          width: w,
          child: _TextEditPanel(editor: editor, ref: ref, apply: apply, onMore: onMore),
        ),
      ],
    ),
  );
}

class _TextEditPanel extends StatefulWidget {
  const _TextEditPanel({required this.editor, required this.ref, required this.apply, this.onMore});
  final core.ScoreEditor editor;
  final core.LayoutRef ref;
  final void Function(void Function(core.ScoreEditor e) op) apply;
  final VoidCallback? onMore;

  @override
  State<_TextEditPanel> createState() => _TextEditPanelState();
}

class _TextEditPanelState extends State<_TextEditPanel> {
  late final String kind = core.ScoreEditor.textKindOf(widget.ref) ?? 'text';
  late final bool own = core.ScoreEditor.ownLook(widget.ref);
  late final String? _start = widget.editor.textOf(widget.ref);
  late final _ctrl = TextEditingController(text: _start ?? '');

  /// Nur dieser Text (sonst alle dieser Art).
  late bool _single = own;
  bool _changed = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  core.TextLook get _look => _single ? widget.editor.lookOf(widget.ref) : widget.editor.score.pageSetup.lookOf(kind);

  void _setLook(core.TextLook l) {
    final join = _changed;
    final ref = widget.ref;
    if (_single) {
      widget.apply((e) => e.setLook(ref, l, joinUndo: join));
    } else {
      widget.apply((e) => e.setTextLook(kind, l, joinUndo: join));
    }
    _changed = true;
    setState(() {});
  }

  void _ok() {
    final t = _ctrl.text;
    if (_start != null && t != _start) {
      final ref = widget.ref;
      widget.apply((e) => e.setTextOf(ref, t));
    }
    Navigator.pop(context);
  }

  void _cancel() {
    if (_changed) widget.apply((e) => e.undo());
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    final scheme = Theme.of(context).colorScheme;
    final ps = widget.editor.score.pageSetup;
    final elementLook = own ? widget.editor.lookOf(widget.ref) : null;
    final style = ps.styleOf(kind, own: _single ? elementLook : null);
    final pt = ps.ptOf(kind, own: _single ? elementLook : null);
    final multiline = kind == 'instructions';
    return Material(
      color: c.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.line),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.text_fields_rounded, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(textKindName(kind), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                ),
                if (widget.onMore != null)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onMore!();
                    },
                    child: Text(tr('Alle Angaben …', 'All details …')),
                  ),
              ],
            ),
            if (_start != null) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _ctrl,
                autofocus: true,
                minLines: 1,
                maxLines: multiline ? 4 : 1,
                textInputAction: multiline ? TextInputAction.newline : TextInputAction.done,
                decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                onSubmitted: multiline ? null : (_) => _ok(),
              ),
            ],
            const SizedBox(height: 10),
            if (own) ...[
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(fontSize: 12.5),
                ),
                segments: [
                  ButtonSegment(value: true, label: Text(tr('Nur dieser Text', 'Only this text'))),
                  ButtonSegment(value: false, label: Text(tr('Alle: ', 'All: ') + textKindName(kind))),
                ],
                selected: {_single},
                onSelectionChanged: (v) => setState(() => _single = v.first),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(tr('Aussehen', 'Look'), style: TextStyle(fontSize: 13, color: c.muted)),
                ),
                LookControls(pt: pt, style: style, look: _look, onChanged: _setLook),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: _cancel, child: Text(tr('Abbrechen', 'Cancel'))),
                const SizedBox(width: 6),
                FilledButton(onPressed: _ok, child: Text(tr('Fertig', 'Done'))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
