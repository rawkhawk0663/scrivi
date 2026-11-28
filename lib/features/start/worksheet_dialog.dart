import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:scrivi_core/scrivi_core.dart' as core;

import '../../app/error_log.dart';
import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/files/pdf_export.dart';
import '../../core/files/score_files.dart';
import '../score/export_dialog.dart';
import '../score/track_dialogs.dart';

/// Arbeitsblatt für den Unterricht: Tonleiter oder Akkorde als neues Stück (danach frei änderbar),
/// oder ein leeres Blatt zum Drucken. Gibt das Stück zurück (null = abgebrochen oder gedruckt).
Future<core.Score?> askWorksheet(BuildContext context) =>
    showDialog<core.Score>(context: context, builder: (_) => const _WorksheetDialog());

enum _Sheet { scale, chords, blank }

class _WorksheetDialog extends StatefulWidget {
  const _WorksheetDialog();

  @override
  State<_WorksheetDialog> createState() => _WorksheetDialogState();
}

class _WorksheetDialogState extends State<_WorksheetDialog> {
  _Sheet _sheet = _Sheet.scale;
  core.NewPieceKind _instrument = core.NewPieceKind.guitarTab;

  /// Grundton (Stammton, Vorzeichen).
  (int, int) _root = (4, 0);
  core.ScaleKind _scale = core.ScaleKind.major;
  int _octaves = 1;
  bool _down = true;

  bool _minor = false;
  bool _sevenths = false;
  late final _chords = TextEditingController(text: _diatonic());

  core.BlankKind _blank = core.BlankKind.both;
  int _strings = 6;
  final _title = TextEditingController();

  /// Grundtöne im Quintenzirkel.
  static const _roots = [
    (0, 0), (4, 0), (1, 0), (5, 0), (2, 0), (6, 0), (3, 1), (0, 1), //
    (3, 0), (6, -1), (2, -1), (5, -1), (1, -1), (4, -1),
  ];

  String _scaleName(core.ScaleKind k) => switch (k) {
    core.ScaleKind.major => tr('Dur', 'Major'),
    core.ScaleKind.naturalMinor => tr('Moll (natürlich)', 'Minor (natural)'),
    core.ScaleKind.harmonicMinor => tr('Moll (harmonisch)', 'Minor (harmonic)'),
    core.ScaleKind.melodicMinor => tr('Moll (melodisch)', 'Minor (melodic)'),
    core.ScaleKind.majorPentatonic => tr('Dur-Pentatonik', 'Major pentatonic'),
    core.ScaleKind.minorPentatonic => tr('Moll-Pentatonik', 'Minor pentatonic'),
    core.ScaleKind.blues => tr('Blues', 'Blues'),
  };

  String get _rootName {
    final n = pitchName(_root.$1, _root.$2);
    return core.Worksheets.isMinor(_scale) && !L10n.isEnglish ? n.toLowerCase() : n;
  }

  String _diatonic() =>
      core.Worksheets.diatonicChords(_root.$1, _root.$2, minor: _minor, sevenths: _sevenths).join(' ');

  String get _defaultTitle => switch (_sheet) {
    _Sheet.scale => tr('$_rootName ${_scaleName(_scale)}', '$_rootName ${_scaleName(_scale).toLowerCase()} scale'),
    _Sheet.chords => tr(
      'Akkorde in ${pitchName(_root.$1, _root.$2)}-${_minor ? 'Moll' : 'Dur'}',
      'Chords in ${pitchName(_root.$1, _root.$2)} ${_minor ? 'minor' : 'major'}',
    ),
    _Sheet.blank => '',
  };

  @override
  void dispose() {
    _chords.dispose();
    _title.dispose();
    super.dispose();
  }

  void _create() {
    final title = _title.text.trim().isNotEmpty ? _title.text.trim() : _defaultTitle;
    final score = switch (_sheet) {
      _Sheet.scale => core.Worksheets.scale(
        step: _root.$1,
        alter: _root.$2,
        kind: _scale,
        instrument: _instrument,
        octaves: _octaves,
        down: _down,
        title: title,
      ),
      _ => core.Worksheets.chords(_chords.text.split(RegExp(r'[\s,|]+')), instrument: _instrument, title: title),
    };
    Navigator.pop(context, score);
  }

  core.PageDisplay get _blankPage =>
      core.Worksheets.blankPage(kind: _blank, strings: _strings, title: _title.text.trim());

  Future<void> _print() async {
    try {
      final bytes = await PdfExport.build([_blankPage], title: _title.text.trim());
      if (!mounted) return;
      await ScoreExport.printPdf(
        context,
        bytes,
        '${ScoreFiles.safeName(_title.text, fallback: tr('Leeres Blatt', 'Blank sheet'))}.pdf',
      );
      if (mounted) Navigator.pop(context);
    } catch (err, st) {
      ErrorLog.record(err, st, where: 'Leeres Blatt drucken');
    }
  }

  Future<void> _savePdf() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await PdfExport.build([_blankPage], title: _title.text.trim());
      final name = '${ScoreFiles.safeName(_title.text, fallback: tr('Leeres Blatt', 'Blank sheet'))}.pdf';
      if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
        if (!mounted) return;
        await ScoreExport.printPdf(context, bytes, name);
        if (mounted) Navigator.pop(context);
        return;
      }
      final loc = await getSaveLocation(
        suggestedName: name,
        acceptedTypeGroups: [
          const XTypeGroup(label: 'PDF', extensions: ['pdf']),
        ],
        confirmButtonText: tr('Speichern', 'Save'),
      );
      if (loc == null) return;
      final target = loc.path.toLowerCase().endsWith('.pdf') ? loc.path : '${loc.path}.pdf';
      await ScoreFiles.writeAtomic(target, bytes);
      messenger.showSnackBar(SnackBar(content: Text(tr('Gespeichert: $target', 'Saved: $target'))));
      if (mounted) Navigator.pop(context);
    } catch (err, st) {
      ErrorLog.record(err, st, where: 'Leeres Blatt speichern');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(
        t,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.muted),
      ),
    );
    Widget segments<T>(List<(T, String)> options, T value, ValueChanged<T> onSelected) => SizedBox(
      width: double.infinity,
      child: SegmentedButton<T>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact),
        segments: [for (final (v, l) in options) ButtonSegment(value: v, label: Text(l))],
        selected: {value},
        onSelectionChanged: (v) => onSelected(v.first),
      ),
    );
    final rootPicker = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final r in _roots)
          ChoiceChip(
            label: Text(pitchName(r.$1, r.$2)),
            selected: r == _root,
            onSelected: (_) => setState(() {
              _root = r;
              _chords.text = _diatonic();
            }),
          ),
      ],
    );
    final instrument = segments(
      [
        (core.NewPieceKind.guitarTab, tr('Gitarre + Tab', 'Guitar + tab')),
        (core.NewPieceKind.guitarNotation, tr('Gitarre', 'Guitar')),
        (core.NewPieceKind.bass, tr('Bass', 'Bass')),
        (core.NewPieceKind.leadSheet, tr('Melodie', 'Melody')),
      ],
      _instrument,
      (v) => setState(() => _instrument = v),
    );
    return AlertDialog(
      title: Text(tr('Arbeitsblatt', 'Worksheet')),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              segments(
                [
                  (_Sheet.scale, tr('Tonleiter', 'Scale')),
                  (_Sheet.chords, tr('Akkorde', 'Chords')),
                  (_Sheet.blank, tr('Leeres Blatt', 'Blank sheet')),
                ],
                _sheet,
                (v) => setState(() => _sheet = v),
              ),
              if (_sheet == _Sheet.scale) ...[
                label(tr('Grundton', 'Root')),
                rootPicker,
                label(tr('Tonleiter', 'Scale')),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final k in core.ScaleKind.values)
                      ChoiceChip(
                        label: Text(_scaleName(k)),
                        selected: k == _scale,
                        onSelected: (_) => setState(() => _scale = k),
                      ),
                  ],
                ),
                label(tr('Umfang', 'Range')),
                Row(
                  children: [
                    Expanded(
                      child: segments(
                        [(1, tr('1 Oktave', '1 octave')), (2, tr('2 Oktaven', '2 octaves'))],
                        _octaves,
                        (v) => setState(() => _octaves = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilterChip(
                      label: Text(tr('auf- und abwärts', 'up and down')),
                      selected: _down,
                      onSelected: (v) => setState(() => _down = v),
                    ),
                  ],
                ),
                label(tr('Instrument', 'Instrument')),
                instrument,
              ],
              if (_sheet == _Sheet.chords) ...[
                label(tr('Tonart', 'Key')),
                rootPicker,
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: segments(
                        [(false, tr('Dur', 'Major')), (true, tr('Moll', 'Minor'))],
                        _minor,
                        (v) => setState(() {
                          _minor = v;
                          _chords.text = _diatonic();
                        }),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: segments(
                        [(false, tr('Dreiklänge', 'Triads')), (true, tr('Vierklänge', 'Sevenths'))],
                        _sevenths,
                        (v) => setState(() {
                          _sevenths = v;
                          _chords.text = _diatonic();
                        }),
                      ),
                    ),
                  ],
                ),
                label(tr('Akkorde (frei änderbar)', 'Chords (edit freely)')),
                TextField(
                  controller: _chords,
                  decoration: InputDecoration(
                    hintText: tr('z. B. C Am F G7', 'e.g. C Am F G7'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                label(tr('Instrument', 'Instrument')),
                instrument,
              ],
              if (_sheet == _Sheet.blank) ...[
                label(tr('Linien', 'Lines')),
                segments(
                  [
                    (core.BlankKind.notation, tr('Noten', 'Notation')),
                    (core.BlankKind.tab, tr('Tabulatur', 'Tab')),
                    (core.BlankKind.both, tr('Noten + Tab', 'Notation + tab')),
                  ],
                  _blank,
                  (v) => setState(() => _blank = v),
                ),
                if (_blank != core.BlankKind.notation) ...[
                  label(tr('Saiten', 'Strings')),
                  segments(
                    [(6, tr('6 (Gitarre)', '6 (guitar)')), (4, tr('4 (Bass)', '4 (bass)'))],
                    _strings,
                    (v) => setState(() => _strings = v),
                  ),
                ],
              ],
              label(tr('Titel', 'Title')),
              TextField(
                controller: _title,
                decoration: InputDecoration(
                  hintText: _sheet == _Sheet.blank ? tr('(ohne)', '(none)') : _defaultTitle,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Abbrechen', 'Cancel'))),
        if (_sheet == _Sheet.blank) ...[
          OutlinedButton(onPressed: _savePdf, child: Text(tr('Als PDF speichern …', 'Save as PDF …'))),
          FilledButton(onPressed: _print, child: Text(tr('Drucken', 'Print'))),
        ] else
          FilledButton(onPressed: _create, child: Text(tr('Erstellen', 'Create'))),
      ],
    );
  }
}
