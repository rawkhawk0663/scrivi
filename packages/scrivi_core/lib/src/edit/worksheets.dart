import 'dart:math' as math;

import '../layout/engraver.dart';
import '../model/chord_library.dart';
import '../model/pitch.dart';
import '../model/score.dart';
import '../render/display.dart';
import '../render/glyphs.dart';
import 'editor.dart';

/// Tonleitern für Arbeitsblätter.
enum ScaleKind { major, naturalMinor, harmonicMinor, melodicMinor, majorPentatonic, minorPentatonic, blues }

/// Leeres Blatt: Notenlinien, Tabulatur oder beides untereinander.
enum BlankKind { notation, tab, both }

/// Arbeitsblätter für den Unterricht: Tonleitern und Akkorde als fertige Stücke (danach frei
/// änderbar) und leere Blätter zum Drucken.
class Worksheets {
  Worksheets._();

  /// Stufen jeder Tonleiter: (Halbtöne über dem Grundton, Stammton-Schritte über dem Grundton).
  static const _degrees = {
    ScaleKind.major: [(0, 0), (2, 1), (4, 2), (5, 3), (7, 4), (9, 5), (11, 6)],
    ScaleKind.naturalMinor: [(0, 0), (2, 1), (3, 2), (5, 3), (7, 4), (8, 5), (10, 6)],
    ScaleKind.harmonicMinor: [(0, 0), (2, 1), (3, 2), (5, 3), (7, 4), (8, 5), (11, 6)],
    ScaleKind.melodicMinor: [(0, 0), (2, 1), (3, 2), (5, 3), (7, 4), (9, 5), (11, 6)],
    ScaleKind.majorPentatonic: [(0, 0), (2, 1), (4, 2), (7, 4), (9, 5)],
    ScaleKind.minorPentatonic: [(0, 0), (3, 2), (5, 3), (7, 4), (10, 6)],
    ScaleKind.blues: [(0, 0), (3, 2), (5, 3), (6, 3), (7, 4), (10, 6)],
  };

  static bool isMinor(ScaleKind k) =>
      k == ScaleKind.naturalMinor ||
      k == ScaleKind.harmonicMinor ||
      k == ScaleKind.melodicMinor ||
      k == ScaleKind.minorPentatonic ||
      k == ScaleKind.blues;

  static const _stepSemis = [0, 2, 4, 5, 7, 9, 11];

  /// Vorzeichen der Dur-Tonart auf einem Grundton (Stammton 0 = C … 6 = H, [alter] −1/0/1).
  static int majorFifths(int step, int alter) => const [0, 2, 4, -1, 1, 3, 5][step] + 7 * alter;

  /// Tonart zu Grundton und Tonleiter (Moll: Vorzeichen der Dur-Tonart eine kleine Terz höher).
  static KeySignature keyFor(int step, int alter, ScaleKind kind) {
    final minor = isMinor(kind);
    final f = majorFifths(step, alter) - (minor ? 3 : 0);
    return KeySignature(f.clamp(-7, 7), minor: minor);
  }

  /// Die Töne der Tonleiter ab [root] (klingend), [octaves] Oktaven hinauf und auf Wunsch wieder hinab.
  static List<Pitch> scalePitches(Pitch root, ScaleKind kind, {int octaves = 1, bool down = true}) {
    final deg = _degrees[kind]!;
    final up = <Pitch>[];
    for (var o = 0; o < octaves; o++) {
      for (final (semi, d) in deg) {
        up.add(_interval(root, semi + 12 * o, d + 7 * o));
      }
    }
    up.add(_interval(root, 12 * octaves, 7 * octaves));
    if (!down) return up;
    // Melodisch Moll abwärts wie natürlich Moll
    final downDeg = kind == ScaleKind.melodicMinor ? _degrees[ScaleKind.naturalMinor]! : deg;
    final downList = <Pitch>[];
    for (var o = octaves - 1; o >= 0; o--) {
      for (final (semi, d) in downDeg.reversed) {
        downList.add(_interval(root, semi + 12 * o, d + 7 * o));
      }
    }
    return [...up, ...downList];
  }

  /// Ton [semi] Halbtöne und [steps] Stammtöne über [root], richtig geschrieben.
  static Pitch _interval(Pitch root, int semi, int steps) {
    final total = root.step + steps;
    final step = total % 7;
    final octave = root.octave + total ~/ 7;
    final midi = root.midi + semi;
    final natural = (octave + 1) * 12 + _stepSemis[step];
    return Pitch(step, (midi - natural).clamp(-2, 2), octave);
  }

  /// Lage des Grundtons: Gitarre ab dem tiefen E, Bass ab dem tiefen E, sonst ab dem mittleren C.
  static Pitch rootFor(int step, int alter, NewPieceKind kind) {
    final low = switch (kind) {
      NewPieceKind.guitarTab || NewPieceKind.guitarNotation => 40,
      NewPieceKind.bass => 28,
      _ => 60,
    };
    var octave = 1;
    while ((octave + 1) * 12 + _stepSemis[step] + alter < low) {
      octave++;
    }
    return Pitch(step, alter, octave);
  }

  /// Tonleiter als Stück: Achtel im 4/4-Takt, mit passender Tonart und (bei Saiten) Tab in einer Lage.
  static Score scale({
    required int step,
    required int alter,
    required ScaleKind kind,
    NewPieceKind instrument = NewPieceKind.guitarTab,
    int octaves = 1,
    bool down = true,
    String title = '',
  }) {
    final notes = scalePitches(rootFor(step, alter, instrument), kind, octaves: octaves, down: down);
    final bars = math.max(1, (notes.length / 8).ceil());
    final score = ScoreEditor.newScore(
      title: title,
      kind: instrument,
      key: keyFor(step, alter, kind),
      bars: bars,
      tempo: 80,
    );
    final e = ScoreEditor(score)..duration = const NoteDuration(NoteValue.eighth);
    final places = _positions(notes, score.tracks.first.staff.tuning);
    for (var i = 0; i < notes.length; i++) {
      e.inputPitch(notes[i], string: places[i]?.$1, fret: places[i]?.$2);
    }
    return e.score;
  }

  /// Griffe für eine Tonleiter in einer Lage: Die Lage beginnt beim Grundton auf der tiefsten Saite,
  /// jeder Ton liegt auf der tiefsten Saite (ab der bisherigen), deren Bund in die Lage passt.
  /// Abwärts dieselben Griffe wie aufwärts. Ohne Saiten oder wenn nichts passt: null.
  static List<(int, int)?> _positions(List<Pitch> notes, List<int> tuning) {
    if (tuning.isEmpty || notes.isEmpty) return List.filled(notes.length, null);
    final rootFret = notes.first.midi - tuning.first;
    final lo = math.max(0, rootFret - 1), hi = math.max(lo + 4, rootFret + 3);
    final byMidi = <int, (int, int)>{};
    var string = 0;
    for (final n in notes) {
      if (byMidi.containsKey(n.midi)) continue;
      (int, int)? found;
      for (var st = string; st < tuning.length && found == null; st++) {
        final f = n.midi - tuning[st];
        if (f >= lo && f <= hi) found = (st, f);
      }
      // Oben über die Lage hinaus: auf der höchsten Saite weiter
      if (found == null && n.midi - tuning.last > hi) found = (tuning.length - 1, n.midi - tuning.last);
      if (found == null) continue;
      byMidi[n.midi] = found;
      string = found.$1;
    }
    return [for (final n in notes) byMidi[n.midi]];
  }

  /// Name eines Tons für Akkordsymbole (C, F#, Bb …).
  static String chordRoot(int step, int alter) =>
      '${const ['C', 'D', 'E', 'F', 'G', 'A', 'B'][step]}${alter > 0 ? '#' * alter : 'b' * -alter}';

  /// Die Akkorde einer Tonart (Stufen I–VII), als Dreiklänge oder Vierklänge.
  static List<String> diatonicChords(int step, int alter, {bool minor = false, bool sevenths = false}) {
    final kind = minor ? ScaleKind.naturalMinor : ScaleKind.major;
    final roots = scalePitches(Pitch(step, alter, 4), kind, down: false).take(7).toList();
    final triads = minor ? ['m', 'dim', '', 'm', 'm', '', ''] : ['', 'm', 'm', '', '', 'm', 'dim'];
    final fours = minor
        ? ['m7', 'm7b5', 'maj7', 'm7', 'm7', 'maj7', '7']
        : ['maj7', 'm7', 'm7', 'maj7', '7', 'm7', 'm7b5'];
    return [for (var i = 0; i < 7; i++) chordRoot(roots[i].step, roots[i].alter) + (sevenths ? fours[i] : triads[i])];
  }

  /// Akkorde als Stück: ein Takt pro Akkord, Akkordsymbol und Griff als ganze Note (bei Saiten),
  /// die Griffbilder stehen oben auf der ersten Seite.
  static Score chords(List<String> names, {NewPieceKind instrument = NewPieceKind.guitarTab, String title = ''}) {
    final list = [
      for (final n in names)
        if (n.trim().isNotEmpty) n.trim(),
    ];
    final score = ScoreEditor.newScore(title: title, kind: instrument, bars: math.max(1, list.length), tempo: 70);
    final track = score.tracks.first;
    final tuning = track.staff.tuning;
    for (var i = 0; i < list.length; i++) {
      track.chords[i] = ChordDef(name: list[i]);
      final frets = tuning.isEmpty ? null : ChordLibrary.voicing(list[i], tuning, capo: track.staff.capo);
      final notes = <Note>[
        if (frets != null)
          for (var s = 0; s < frets.length && s < tuning.length; s++)
            if (frets[s] >= 0)
              Note(
                pitch: Pitch.fromMidi(tuning[s] + track.staff.capo + frets[s], fifths: _flatRoot(list[i]) ? -1 : 1),
                string: s,
                fret: frets[s],
              ),
      ];
      final bar = track.bars[i];
      track.bars[i] = Bar(
        clef: bar.clef,
        voices: [
          Voice([Beat(duration: const NoteDuration(NoteValue.whole), notes: notes, chordId: i)]),
        ],
      );
    }
    return score;
  }

  /// Töne eines Akkords mit b schreiben? Nach den Vorzeichen der Tonart seines Grundtons
  /// (Moll-Akkorde wie Moll-Tonarten: Gm mit b, F♯m7♭5 mit Kreuzen).
  static bool _flatRoot(String name) {
    final m = RegExp(r'^([A-G])([#b]?)(m(?!aj))?').firstMatch(name);
    if (m == null) return false;
    final step = 'CDEFGAB'.indexOf(m.group(1)!);
    final alter = switch (m.group(2)) {
      '#' => 1,
      'b' => -1,
      _ => 0,
    };
    return majorFifths(step, alter) - (m.group(3) != null ? 3 : 0) < 0;
  }

  /// Leeres Blatt zum Drucken: so viele Zeilen, wie auf die Seite passen.
  static PageDisplay blankPage({
    BlankKind kind = BlankKind.both,
    int strings = 6,
    String title = '',
    PageSetup setup = PageSetup.standard,
  }) {
    final o = const LayoutOptions().withPage(setup);
    final page = PageDisplay(o.pageWidth, o.pageHeight, spaceMm: o.spaceMm);
    final x0 = o.marginLeft, x1 = o.pageWidth - o.marginRight;
    final lineT = Glyphs.engraving('staffLineThickness', 0.13);
    const tabGap = 1.5;
    var y = o.marginTop;
    if (title.trim().isNotEmpty) {
      y += 3.0;
      page.items.add(
        TextItem(title.trim(), o.pageWidth / 2, y, TextRole.title, 3.2, align: TextAlign.center, bold: true),
      );
      y += 4.0;
    }
    final notation = kind != BlankKind.tab, tab = kind != BlankKind.notation;
    final tabH = (strings - 1) * tabGap;
    final systemH = (notation ? 4.0 : 0) + (notation && tab ? 3.0 : 0) + (tab ? tabH : 0);
    const gap = 6.0;
    y += 2.0;
    while (y + systemH <= o.pageHeight - o.marginBottom) {
      var top = y;
      if (notation) {
        for (var k = 0; k < 5; k++) {
          page.items.add(LineItem(x0, top + k, x1, top + k, lineT));
        }
        page.items.add(GlyphItem(tab ? 'gClef8vb' : 'gClef', x0 + 0.9, top + 3));
        page.items.add(LineItem(x0, top, x0, top + 4, 0.16));
        page.items.add(LineItem(x1, top, x1, top + 4, 0.16));
        top += 4.0 + (tab ? 3.0 : 0);
      }
      if (tab) {
        for (var k = 0; k < strings; k++) {
          page.items.add(LineItem(x0, top + k * tabGap, x1, top + k * tabGap, lineT));
        }
        final clef = strings <= 4 ? '4stringTabClef' : '6stringTabClef';
        final g = Glyphs.get(clef);
        final scale = (tabH * 0.82) / g.height;
        page.items.add(GlyphItem(clef, x0 + 0.9, top + tabH / 2 - (g.top + g.bottom) / 2 * scale, scale: scale));
        page.items.add(LineItem(x0, top, x0, top + tabH, 0.16));
        page.items.add(LineItem(x1, top, x1, top + tabH, 0.16));
      }
      y += systemH + gap;
    }
    return page;
  }
}
