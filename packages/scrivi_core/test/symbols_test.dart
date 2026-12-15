import 'package:scrivi_core/scrivi_core.dart';
import 'package:test/test.dart';

List<String> _glyphs(Score s, {LayoutOptions options = const LayoutOptions()}) => Engraver(
  s,
  options: options,
).layout().pages.expand((p) => p.items).whereType<GlyphItem>().map((g) => g.name).toList();

void main() {
  ScoreEditor melody() {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, bars: 3));
    e.duration = const NoteDuration(NoteValue.quarter);
    e.inputStep(0); // C
    e.moveBeat(-1);
    return e;
  }

  test('Vorzeichen: ♯ hebt die Note auf ihrer Linie, 𝄫 und Erinnerung in Klammern', () {
    final e = melody();
    final before = e.currentBeat!.notes.single.pitch;
    e.setAccidental(1);
    final n = e.currentBeat!.notes.single;
    expect(n.pitch.midi, before.midi + 1);
    expect(n.pitch.step, before.step);
    expect(_glyphs(e.score), contains('accidentalSharp'));
    e.setAccidental(-2);
    expect(e.currentBeat!.notes.single.pitch.midi, before.midi - 2);
    expect(_glyphs(e.score), contains('accidentalDoubleFlat'));
    e.setAccidental(0);
    e.toggleCourtesy();
    final g = _glyphs(e.score);
    expect(g, containsAll(['accidentalNatural', 'accidentalParensLeft', 'accidentalParensRight']));
    expect(
      ScriviFormat.decode(ScriviFormat.encode(e.score)).tracks[0].bars[0].voices[0].beats[0].notes[0].courtesy,
      isTrue,
    );
  });

  test('Doppelpunkt, Quintole, Vorschlag', () {
    final e = melody();
    e.toggleDoubleDot();
    expect(e.currentBeat!.duration.dots, 2);
    expect(e.currentBeat!.duration.length, Fraction(7, 16));
    final e2 = melody();
    e2.setDuration(NoteValue.eighth);
    e2.toggleTuplet(5);
    final beats = e2.beatsOf(0).where((b) => b.duration.tuplet != null).toList();
    expect(beats.length, 5);
    expect(beats.first.duration.tuplet!.actual, 5);
    expect(beats.first.duration.tuplet!.normal, 4);
    // Noten in die freien Plätze der Quintole schreiben: sie bleibt ganz
    for (var k = 0; k < 4; k++) {
      e2.moveBeat(1);
      e2.inputStep(k + 1);
    }
    final quint = e2.beatsOf(0).where((b) => b.duration.tuplet != null).toList();
    expect(quint.length, 5);
    expect(quint.every((b) => !b.isRest), isTrue);
    var sum = Fraction.zero;
    for (final b in e2.beatsOf(0)) {
      sum = sum + b.duration.length;
    }
    expect(sum, Fraction(1, 1));
    e2.cursor = const EditCursor(bar: 0);
    e2.toggleTuplet(5);
    expect(e2.beatsOf(0).any((b) => b.duration.tuplet != null), isFalse);
    // Vorschlag: die nächste Note kommt vor den Schlag
    final e3 = melody();
    e3.toggleGrace();
    expect(e3.graceNext, isTrue);
    e3.inputStep(1); // D als Vorschlag
    final b0 = e3.beatsOf(0);
    expect(b0.first.grace, GraceType.beforeBeat);
    expect(b0[1].notes.single.pitch.step, 0); // die Hauptnote C bleibt
    expect(e3.hasGraceBefore, isTrue);
    e3.toggleGrace();
    expect(e3.beatsOf(0).any((b) => b.grace != GraceType.none), isFalse);
  });

  test('Häuser, Sprungzeichen, Wiederholungszeichen für einen Takt', () {
    final e = melody();
    e.cursor = const EditCursor(bar: 1);
    e.setEndings({1});
    e.toggleDirection(Direction.segno);
    expect(e.score.masterBars[1].endings, {1});
    expect(e.score.masterBars[1].directions, contains(Direction.segno));
    // % in Takt 2: Noten von Takt 1 werden mitkopiert und klingen
    e.setSimile(1);
    expect(e.score.tracks[0].bars[1].simile, 1);
    expect(e.beatsOf(1).first.notes.single.pitch.step, 0);
    expect(_glyphs(e.score), contains('repeat1Bar'));
    // Vorlage ändern: das Zeichen folgt
    e.cursor = const EditCursor(bar: 0);
    e.inputStep(4); // G
    expect(e.score.tracks[0].bars[1].simile, 1);
    expect(e.beatsOf(1).first.notes.single.pitch.step, 4);
    // Im Takt mit dem Zeichen schreiben: das Zeichen fällt weg
    e.cursor = const EditCursor(bar: 1);
    e.inputStep(2);
    expect(e.score.tracks[0].bars[1].simile, 0);
  });

  test('8va: Noten eine Oktave tiefer geschrieben, mit Linie', () {
    final e = melody();
    double headY(Score sc) {
      final page = Engraver(sc).layout().pages.first;
      final head = page.items.whereType<GlyphItem>().firstWhere((g) => g.name == 'noteheadBlack');
      return head.y - page.systems.first.staffTop!;
    }

    final yBefore = headY(e.score);
    e.setOttava(1);
    expect(e.currentBeat!.ottava, 1);
    final items = Engraver(e.score).layout().pages.first.items;
    final yAfter = headY(e.score);
    expect(yAfter - yBefore, closeTo(3.5, 1e-9)); // eine Oktave = 3,5 Linienabstände tiefer
    expect(items.whereType<GlyphItem>().map((g) => g.name), contains('ottavaAlta'));
    expect(items.whereType<LineItem>().any((l) => l.dash != null), isTrue);
    e.setOttava(1);
    expect(e.currentBeat!.ottava, 0);
  });

  test('Gitarre (Paket 2): Zeichen in Tab und Noten, Klang', () {
    final e = ScoreEditor(ScoreEditor.newScore(bars: 2));
    e.duration = const NoteDuration(NoteValue.half);
    e.cursor = const EditCursor(string: 3);
    e.inputFret(2);
    e.toggleTechnique(Technique.artificialHarmonic);
    e.toggleTechnique(Technique.trill);
    e.setFade(1);
    e.moveBeat(1);
    // Akkord, gebrochen aufwärts, mit Hinausgleiten
    e.cursor = e.cursor.copyWith(string: 2);
    e.inputFret(2);
    e.cursor = e.cursor.copyWith(string: 3);
    e.inputFret(2);
    e.cursor = e.cursor.copyWith(string: 4);
    e.inputFret(1);
    e.setArpeggio(1);
    e.toggleTechnique(Technique.slideOutDown);
    e.setWhammy(-1);
    final page = Engraver(e.score).layout().pages.first;
    final texts = page.items.whereType<TextItem>().map((t) => t.text).join(' ');
    expect(texts, contains('A.H.'));
    expect(texts, contains('w/bar'));
    expect(page.items.whereType<GlyphItem>().map((g) => g.name), containsAll(['ornamentTrill', 'arrowheadBlackUp']));
    // Gespeichert
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    final b0 = back.tracks[0].bars[0].voices[0].beats;
    expect(b0[0].notes.single.harmonicType, 1);
    expect(b0[0].notes.single.trill, 2);
    expect(b0[0].fade, 1);
    expect(b0[1].arpeggio, 1);
    expect(b0[1].whammy, -1);
    // Klang
    final plan = PlaybackPlan.build(e.score);
    final notes = plan.tracks[0].notes;
    final first = notes.where((n) => n.start < 1.19).toList();
    expect(first.map((n) => n.midi).toSet().length, 2); // Triller: Hauptton und oberer Ton
    expect(first.first.midi, e.score.tracks[0].bars[0].voices[0].beats[0].notes.single.pitch.midi + 12); // A.H.
    expect(first.first.fade, 1);
    final chord = notes.where((n) => n.start >= 1.19).toList()..sort((a, b) => a.start.compareTo(b.start));
    expect(chord.length, 3);
    expect(chord[1].start - chord[0].start, closeTo(0.06, 1e-9));
    expect(chord.first.midi, lessThan(chord.last.midi)); // aufwärts: tiefster zuerst
    expect(chord.every((n) => n.slideOut == -1 || n.slideOut == 0), isTrue);
    expect(chord.any((n) => n.bend.isNotEmpty), isTrue); // Hebel als kurzes Hinunter und Zurück
  });

  test('Copyright bekommt das ©-Zeichen von selbst', () {
    expect(const ScoreInfo(copyright: '2026 Muster').copyrightLine, '© 2026 Muster');
    expect(const ScoreInfo(copyright: '© 2026 Muster').copyrightLine, '© 2026 Muster');
    expect(const ScoreInfo(copyright: 'Copyright 2026').copyrightLine, 'Copyright 2026');
    expect(const ScoreInfo().copyrightLine, '');
  });

  test('Paket 3: Fingersätze, Saitennummer, Pedal', () {
    final e = ScoreEditor(ScoreEditor.newScore(bars: 2));
    e.duration = const NoteDuration(NoteValue.quarter);
    e.cursor = const EditCursor(string: 3);
    e.inputFret(2);
    e.setFinger(left: 2);
    e.setFinger(right: 2);
    e.toggleTechnique(Technique.stringNumber);
    var n = e.currentBeat!.notes.single;
    expect((n.leftFinger, n.rightFinger, n.stringNumber), (2, 2, true));
    expect(e.fingerAtCursor(), 2);
    final g = _glyphs(e.score);
    expect(g, containsAll(['fingering2', 'fingeringILower', 'fingering3'])); // ③ = Saite 3 von oben
    e.setFinger(left: 2); // nochmals = weg
    expect(e.currentBeat!.notes.single.leftFinger, 0);
    e.setFinger(left: 5);
    expect(_glyphs(e.score), contains('fingeringTUpper'));
    n = ScriviFormat.decode(ScriviFormat.encode(e.score)).tracks[0].bars[0].voices[0].beats[0].notes[0];
    expect((n.leftFinger, n.rightFinger, n.stringNumber), (5, 2, true));

    // Pedal: Töne klingen bis zum Loslassen (Melodie ohne Saiten)
    final m = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, bars: 2));
    m.duration = const NoteDuration(NoteValue.quarter);
    m.inputStep(0);
    m.moveBeat(-1);
    m.setPedal(1);
    m.moveBeat(1);
    m.inputStep(2);
    m.moveBeat(1);
    m.setPedal(2);
    expect(_glyphs(m.score), containsAll(['keyboardPedalPed', 'keyboardPedalUp']));
    final notes = PlaybackPlan.build(m.score).tracks.first.notes;
    final quarter = PlaybackPlan.build(m.score).bars.first.duration / 4;
    final first = notes.firstWhere((p) => p.start < 0.01);
    final second = notes.firstWhere((p) => (p.start - quarter).abs() < 0.01);
    expect(first.duration, greaterThan(quarter * 1.5)); // klingt über den eigenen Schlag hinaus
    expect(first.end, closeTo(second.end, 0.01)); // beide bis zum Loslassen
    expect(ScriviFormat.decode(ScriviFormat.encode(m.score)).tracks[0].bars[0].voices[0].beats[0].pedal, 1);
  });

  test('Layout: Elemente verschieben, Anfasser mit Anker', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, title: 'Lied', bars: 2));
    e.setChordLine('G | C');
    LayoutHandle find(String key) => Engraver(e.score).layout().pages.first.handles.firstWhere((h) => h.ref.key == key);
    final title = find('title');
    final chord = find('chord');
    expect(chord.label, contains('G'));
    // Akkord hängt an seiner Note über der obersten Linie
    expect(chord.bottom, lessThan(chord.anchorY));
    e.setNudge(chord.ref, const Nudge(1, -2));
    final moved = find('chord');
    expect(moved.left, closeTo(chord.left + 1, 0.01));
    expect(moved.top, closeTo(chord.top - 2, 0.01));
    e.setNudge(title.ref, const Nudge(0, 3));
    expect(find('title').top, closeTo(title.top + 3, 0.01));
    // In der Datei und zurück
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    expect(back.headNudge('part0', 'title'), const Nudge(0, 3));
    expect(back.tracks[0].bars[0].voices[0].beats[0].nudges['chord'], const Nudge(1, -2));
    e.undo();
    expect(e.nudgeOf(title.ref), Nudge.zero);
    e.resetAllNudges();
    expect(e.nudgeOf(chord.ref), Nudge.zero);
  });

  test('Seite einrichten: Papier, Notengrösse, Takte pro Zeile, Nummern', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, title: 'Seite', bars: 24));
    final normal = Engraver(e.score).layout().pages;
    expect(normal.first.width, closeTo(120, 0.01));
    e.setPageSetup(e.score.pageSetup.copyWith(landscape: true));
    expect(Engraver(e.score).layout().pages.first.width, closeTo(297 / 1.75, 0.01));
    e.setPageSetup(e.score.pageSetup.copyWith(landscape: false, spaceMm: 2.5), joinUndo: true);
    final big = Engraver(e.score).layout().pages;
    expect(big.first.width, closeTo(84, 0.01)); // grössere Noten: weniger Linienabstände pro Seite
    expect(big.first.spaceMm, 2.5);
    e.setPageSetup(PageSetup.standard.copyWith(barsPerLine: 3, barNumbers: 2, pageNumbers: 3));
    final pages = Engraver(e.score).layout().pages;
    for (final sys in pages.expand((p) => p.systems)) {
      expect(sys.lastBar - sys.firstBar + 1, lessThanOrEqualTo(3));
    }
    expect(pages.first.systems.first.lastBar, 2);
    final texts = pages.expand((p) => p.items).whereType<TextItem>().map((t) => t.text).toSet();
    expect(texts, containsAll(['2', '3', '4'])); // jede Taktnummer
    expect(texts.any((t) => t.contains(' / ')), isFalse); // keine Seitenzahlen
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score)).pageSetup;
    expect((back.barsPerLine, back.barNumbers, back.pageNumbers), (3, 2, 3));
    // Ein Schritt rückgängig: Querformat und Notengrösse zusammen
    e.undo();
    e.undo();
    expect(e.score.pageSetup.isStandard, isTrue);
  });

  test('Umbrüche: neue Zeile, neue Seite, zusammenhalten; Zeile verschieben', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, title: 'Umbruch', bars: 40));
    List<PageDisplay> pages() => Engraver(e.score).layout().pages;
    final before = pages().first.systems.first.lastBar;
    expect(before, greaterThan(2));
    e.setBreak(1, 1); // neue Zeile nach Takt 2
    expect(pages().first.systems.first.lastBar, 1);
    e.setBreak(1, 2); // neue Seite nach Takt 2
    final p = pages();
    expect(p.length, greaterThanOrEqualTo(2));
    expect(p.first.systems.last.lastBar, 1);
    expect(p[1].systems.first.firstBar, 2);
    e.setBreak(1, 0);
    expect(pages().first.systems.first.lastBar, before);
    // + und − am Ende einer Zeile: nur diese und die nächste Zeile ändern sich
    List<(int, int)> lines() => [for (final s in pages().expand((p) => p.systems)) (s.firstBar, s.lastBar)];
    final l0 = lines();
    e.lineMore(l0[0].$2, l0[1].$2);
    final l1 = lines();
    expect(l1[0], (l0[0].$1, l0[0].$2 + 1)); // auch über die Breite hinaus
    expect(l1[1], (l0[1].$1 + 1, l0[1].$2));
    expect(l1.sublist(2), l0.sublist(2));
    e.lineLess(l1[1].$1, l1[1].$2, l1[2].$2);
    final l2 = lines();
    expect(l2[1], (l1[1].$1, l1[1].$2 - 1));
    expect(l2[2], (l1[2].$1 - 1, l1[2].$2));
    expect(l2.sublist(3), l1.sublist(3));
    e.togglePageAfter(l2[0].$2);
    expect(pages()[1].systems.first.firstBar, l2[1].$1);
    e.togglePageAfter(l2[0].$2);
    expect(lines(), l2);
    e.resetAllNudges();
    // Zeile verschieben: nur senkrecht, die folgenden rutschen mit
    final sys = pages().first.systems;
    final h = pages().first.handles.firstWhere((h) => h.ref.key == 'system' && h.ref.bar == sys[1].firstBar);
    e.setNudge(h.ref, const Nudge(5, 3));
    expect(e.nudgeOf(h.ref), const Nudge(0, 3));
    final moved = pages().first.systems;
    expect(moved[1].top, closeTo(sys[1].top + 3, 0.01));
    expect(moved[0].top, closeTo(sys[0].top, 0.01));
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    expect(back.barNudge('part0', sys[1].firstBar, 'system'), const Nudge(0, 3));
  });

  test('Schriften und Textgrössen: auf der Seite, gemessen, gespeichert', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, title: 'Schrift', bars: 4));
    e.setChordLine('C | G7 | Am | F');
    final widths = <String>[];
    final measurer = _Recording(widths);
    final setup = PageSetup.standard.withFont('chord', 'kalam').withFont('title', 'garamond').withScale('title', 1.5);
    e.setPageSetup(setup);
    final page = Engraver(e.score, measurer: measurer).layout().pages.first;
    expect(page.fontFor(TextRole.chord), 'kalam');
    expect(page.fontFor(TextRole.title), 'garamond');
    expect(page.fontFor(TextRole.lyrics), 'plex'); // Grundwert
    expect(widths, contains('chord:kalam'));
    final title = page.items.whereType<TextItem>().firstWhere((t) => t.role == TextRole.title);
    expect(title.size, closeTo(3.2 * 1.5, 0.001));
    // Grundwerte fallen aus der Datei
    expect(setup.withFont('chord', 'sora').fonts.containsKey('chord'), isFalse);
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score)).pageSetup;
    expect(back.fontOf('chord'), 'kalam');
    expect(back.scaleOf('title'), 1.5);
    expect(back.scaleOf('lyrics'), 1.0);
  });

  test('Texte: Grösse in Punkt, fett, kursiv, unterstrichen; pro Textart und pro Element', () {
    final e = ScoreEditor(ScoreEditor.newScore(title: 'Lied', bars: 2));
    e.setChordLine('C | G');
    PageDisplay page() => Engraver(e.score).layout().pages.first;
    // Der letzte: Akkorde über den Noten kommen nach den Griffbildern oben
    TextItem text(String s) => page().items.whereType<TextItem>().lastWhere((t) => t.text == s);

    // Grundwerte bleiben wie bisher; die Grösse in Punkt passt zur Notengrösse
    final title = text('Lied');
    expect(title.bold, isTrue);
    expect(e.score.pageSetup.ptOf('title'), closeTo(title.size * 1.75 / TextLook.mmPerPt, 0.01));

    e.setTextLook('title', const TextLook(pt: 20, bold: false, italic: true, underline: true));
    final t2 = text('Lied');
    expect(t2.size, closeTo(20 * TextLook.mmPerPt / 1.75, 0.001));
    expect([t2.bold, t2.italic, t2.underline], [false, true, true]);
    // Punkt bleibt Punkt, auch wenn die Noten grösser werden
    e.setPageSetup(e.score.pageSetup.copyWith(spaceMm: 2.0));
    expect(text('Lied').size, closeTo(20 * TextLook.mmPerPt / 2.0, 0.001));

    // Ein einzelner Akkord: grösser und unterstrichen, der andere bleibt
    final c = page().handles.firstWhere((h) => h.ref.key == 'chord' && h.label.contains('C'));
    expect(ScoreEditor.textKindOf(c.ref), 'chord');
    final before = text('G').size;
    e.setLook(c.ref, const TextLook(pt: 18, underline: true));
    expect(text('C').size, closeTo(18 * TextLook.mmPerPt / 2.0, 0.001));
    expect(text('G').size, closeTo(before, 0.001));
    expect(page().items.whereType<LineItem>().length, greaterThan(0));

    // Text direkt ändern
    final h = page().handles.firstWhere((h) => h.ref.key == 'title');
    expect(e.textOf(h.ref), 'Lied');
    e.setTextOf(h.ref, 'Neues Lied');
    expect(e.score.info.title, 'Neues Lied');
    e.setTextOf(c.ref, 'Am7');
    expect(e.textOf(c.ref), 'Am7');
    expect(e.lookOf(c.ref).pt, 18);

    // Speichern und Lesen
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    expect(back.pageSetup.lookOf('title'), const TextLook(pt: 20, bold: false, italic: true, underline: true));
    expect(
      back.tracks.first.bars.first.voices.first.beats.first.looks['chord'],
      const TextLook(pt: 18, underline: true),
    );
    e.clearElementLooks();
    expect(e.lookOf(c.ref), TextLook.none);
  });

  test('Griffbilder von Hand ändern: Punkte, ×, ○ und Bund bleiben gespeichert', () {
    final e = ScoreEditor(ScoreEditor.newScore(title: 'Griffe', bars: 2));
    e.setChordLine('C | G');
    e.setChordStyle(e.score.chordStyle.copyWith(show: 2));
    PageDisplay page() => Engraver(e.score).layout().pages.first;
    // Doppelklick-Stellen: oben in der Übersicht und über den Noten
    final spots = page().handles.where((h) => h.hotspot).toList();
    expect(spots.where((h) => h.label == 'C'), hasLength(2));
    expect(e.diagramOf(0, 'C')!.frets, [-1, 3, 2, 0, 1, 0]);

    const mine = ChordDiagram(stringCount: 6, baseFret: 1, frets: [-1, 3, 2, 0, 1, 3], edited: true);
    e.setChordDiagram(0, 'C', mine);
    expect(e.diagramOf(0, 'C')!.frets, mine.frets);
    // Auch mit nur zwei Saiten bleibt ein bearbeitetes Griffbild stehen
    const two = ChordDiagram(stringCount: 6, baseFret: 5, frets: [-1, -1, -1, -1, 5, 7], edited: true);
    e.setChordDiagram(0, 'G', two);
    expect(e.diagramOf(0, 'G')!.frets, two.frets);
    expect(page().items.whereType<TextItem>().any((t) => t.text == '5fr'), isTrue);

    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    final c = back.tracks.first.chords.values.firstWhere((d) => d.name == 'C').diagram!;
    expect(c.edited, isTrue);
    expect(c.frets, mine.frets);
    // Wie vorgegeben: wieder aus der Sammlung; Rückgängig holt die Änderung zurück
    e.setChordDiagram(0, 'C', null);
    expect(e.diagramOf(0, 'C')!.frets, [-1, 3, 2, 0, 1, 0]);
    e.undo();
    expect(e.diagramOf(0, 'C')!.frets, mine.frets);
  });

  test('Grössen: Untertitel, Interpret und Griffbilder einzeln', () {
    final e = ScoreEditor(ScoreEditor.newScore(title: 'Gross', bars: 2));
    e.setScoreInfo(e.score.info.copyWith(subtitle: 'Unter', artist: 'Band'));
    e.setChordLine('C | G');
    e.setChordStyle(e.score.chordStyle.copyWith(show: 2));
    PageDisplay page() => Engraver(e.score).layout().pages.first;
    TextItem text(String s) => page().items.whereType<TextItem>().firstWhere((t) => t.text == s);
    double height(String key) {
      final h = page().handles.firstWhere((h) => h.ref.key == key);
      return h.bottom - h.top;
    }

    final sub = text('Unter').size, artist = text('Band').size;
    final diagrams = height('diagrams'), chord = height('chord');
    // Ohne eigene Angabe folgt der Untertitel dem Titel
    e.setPageSetup(e.score.pageSetup.withScale('title', 1.2));
    expect(text('Unter').size, closeTo(sub * 1.2, 0.001));
    var ps = e.score.pageSetup
        .withScale('subtitle', 0.8)
        .withScale('artist', 1.5)
        .withScale('diagrams', 1.4)
        .withScale('inlineDiagrams', 1.5);
    e.setPageSetup(ps);
    expect(text('Unter').size, closeTo(sub * 0.8, 0.001));
    expect(text('Band').size, closeTo(artist * 1.5, 0.001));
    expect(height('diagrams'), greaterThan(diagrams * 1.3));
    expect(height('chord'), greaterThan(chord * 1.2));
    // Gespeichert; Untertitel 100 % bleibt, auch wenn der Titel grösser ist
    ps = ps.withScale('subtitle', 1.0);
    expect(ps.scaleOf('subtitle'), 1.0);
    e.setPageSetup(ps);
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score)).pageSetup;
    expect(back.scaleOf('subtitle'), 1.0);
    expect(back.scaleOf('title'), 1.2);
    expect(back.scaleOf('inlineDiagrams'), 1.5);
    // Gleich wie der Titel: kein eigener Eintrag
    expect(ps.withScale('subtitle', 1.2).fontScales.containsKey('subtitle'), isFalse);
  });

  test('Ziehen mit Vorschau ist ein Rückgängig-Schritt', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, title: 'Lied', bars: 2));
    final title = Engraver(e.score).layout().pages.first.handles.firstWhere((h) => h.ref.key == 'title');
    e.setNudge(title.ref, const Nudge(0, 1));
    e.setNudge(title.ref, const Nudge(0, 2), joinUndo: true);
    e.setNudge(title.ref, const Nudge(0, 3), joinUndo: true);
    e.setPageSetup(e.score.pageSetup.copyWith(lineGap: 1.5));
    e.setPageSetup(e.score.pageSetup.copyWith(lineGap: 2.0), joinUndo: true);
    expect(e.score.pageSetup.lineGap, 2.0);
    e.undo();
    expect(e.score.pageSetup.lineGap, 1.0);
    expect(e.nudgeOf(title.ref), const Nudge(0, 3));
    e.undo();
    expect(e.nudgeOf(title.ref), Nudge.zero);
  });

  test('Layout: Liedtext, Fingersatz und Griffbilder verschieben', () {
    final e = ScoreEditor(ScoreEditor.newScore(title: 'Lied', bars: 2));
    e.duration = const NoteDuration(NoteValue.quarter);
    e.cursor = const EditCursor(string: 3);
    e.inputFret(2);
    e.setFinger(right: 2);
    e.moveBeat(1);
    e.inputFret(4);
    e.cursor = const EditCursor();
    e.setLyricsText('Hal-lo');
    e.setChordLine('C | G');
    LayoutHandle handle(String key) =>
        Engraver(e.score).layout().pages.first.handles.firstWhere((h) => h.ref.key == key);
    double lyricY() =>
        Engraver(e.score).layout().pages.first.items.whereType<TextItem>().firstWhere((t) => t.text == 'Hal-').y;
    final y0 = lyricY();
    final staff0 = Engraver(e.score).layout().pages.first.systems.first.top;
    e.setNudge(handle('lyrics').ref, const Nudge(0, 2));
    expect(lyricY(), closeTo(y0 + 2, 0.01));
    expect(Engraver(e.score).layout().pages.first.systems.first.top, closeTo(staff0, 0.01));
    final f = handle('finger');
    e.setNudge(f.ref, const Nudge(1, -1));
    expect(handle('finger').left, closeTo(f.left + 1, 0.01));
    final d = handle('diagrams');
    e.setNudge(d.ref, const Nudge(5, 0));
    expect(handle('diagrams').left, closeTo(d.left + 5, 0.01));
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    expect(back.headNudge('part0', 'diagrams'), const Nudge(5, 0));
  });

  test('Partitur: Klammern, geschweifte Klammer, leere Spuren ausblenden', () {
    final e = ScoreEditor(ScoreEditor.newScore(title: 'Band', bars: 12));
    e.duration = const NoteDuration(NoteValue.whole);
    e.cursor = const EditCursor(string: 3);
    e.inputFret(2);
    final g = e.score.tracks.first;
    e.score.tracks.add(Track(name: 'Bass', staff: g.staff, bars: [for (final b in g.bars) b], program: 33));
    for (final n in ['Klavier (1)', 'Klavier (2)']) {
      e.score.tracks.add(
        Track(
          name: n,
          staff: const StaffDef(),
          bars: [for (var i = 0; i < 12; i++) Bar(clef: Clef.treble, voices: const [])],
          program: 0,
        ),
      );
    }
    List<PageDisplay> pages() => ScoreEngraver(e.score).layout().pages;
    final p0 = pages().first;
    final glyphs = p0.items.whereType<GlyphItem>().map((g) => g.name).toSet();
    expect(glyphs, containsAll(['bracketTop', 'bracketBottom']));
    final names = p0.items.whereType<TextItem>().map((t) => t.text).toList();
    expect(names, contains('Klavier')); // einmal neben der geschweiften Klammer
    expect(names.where((t) => t.startsWith('Klavier (')), isEmpty);
    final systemsBefore = pages().expand((p) => p.systems).length;
    e.setPageSetup(e.score.pageSetup.copyWith(hideEmpty: true));
    final hidden = pages();
    // Ab der zweiten Zeile spielt nur noch die Gitarre (Takt 1) bzw. niemand: je eine Spur pro Zeile
    expect(hidden.expand((p) => p.systems).length, lessThan(systemsBefore));
    expect(ScriviFormat.decode(ScriviFormat.encode(e.score)).pageSetup.hideEmpty, isTrue);
  });

  test('Seiten füllen: Zeilen gleichmässig bis zum unteren Rand; Zeilen zurücksetzen', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, title: 'Voll', bars: 80));
    e.setPageSetup(e.score.pageSetup.copyWith(barsPerLine: 2));
    final before = Engraver(e.score).layout().pages;
    expect(before.length, greaterThan(1));
    e.setPageSetup(e.score.pageSetup.copyWith(fillPages: true));
    final pages = Engraver(e.score).layout().pages;
    final o = LayoutOptions().withPage(e.score.pageSetup);
    expect(pages.first.systems.last.bottom, closeTo(o.pageHeight - o.marginBottom, 0.01));
    expect(pages.first.systems.first.top, closeTo(before.first.systems.first.top, 0.01));
    // Gleiche Abstände zwischen den Zeilen (bei gleich hohen Zeilen)
    final s = pages.first.systems;
    final gaps = [for (var k = 1; k < s.length; k++) s[k].top - s[k - 1].bottom];
    for (final g in gaps) {
      expect(g, closeTo(gaps.first, 0.6));
    }
    // Die letzte Seite bleibt oben
    expect(pages.last.systems.first.top, closeTo(before.last.systems.first.top, 0.01));
    expect(ScriviFormat.decode(ScriviFormat.encode(e.score)).pageSetup.fillPages, isTrue);
    e.setNudge(LayoutRef('system', bar: s[1].firstBar), const Nudge(0, 2));
    expect(e.score.barNudge('part0', s[1].firstBar, 'system').isZero, isFalse);
    e.clearSystemNudges();
    expect(
      List.generate(e.score.masterBars.length, (i) => e.score.barNudge('part0', i, 'system')).every((n) => n.isZero),
      isTrue,
    );
  });

  test('P.M. und let ring: ohne Tab über den Noten, zwei Reihen bei Überschneidung, verschiebbar', () {
    final e = ScoreEditor(ScoreEditor.newScore(title: 'PM', bars: 2));
    e.duration = const NoteDuration(NoteValue.quarter);
    for (var i = 0; i < 4; i++) {
      e.cursor = EditCursor(beat: i, string: 2);
      e.inputFret(2);
      e.cursor = EditCursor(beat: i, string: 2);
      if (i < 3) e.toggleTechnique(Technique.palmMute);
      if (i > 0) e.toggleTechnique(Technique.letRing);
    }
    List<TextItem> labels(LayoutOptions o) => Engraver(
      e.score,
      options: o,
    ).layout().pages.first.items.whereType<TextItem>().where((t) => t.text == 'P.M.' || t.text == 'let ring').toList();
    final notes = labels(const LayoutOptions(showTab: false));
    expect(notes.map((t) => t.text).toSet(), {'P.M.', 'let ring'});
    final pm = notes.firstWhere((t) => t.text == 'P.M.'), lr = notes.firstWhere((t) => t.text == 'let ring');
    expect(lr.y, lessThan(pm.y - 1)); // eigene Reihe, weil sie sich überschneiden
    final staffTop = Engraver(
      e.score,
      options: const LayoutOptions(showTab: false),
    ).layout().pages.first.systems.first.staffTop!;
    expect(pm.y, lessThan(staffTop)); // über den Noten
    final page = Engraver(e.score).layout().pages.first;
    final h = page.handles.firstWhere((h) => h.ref.key == 'pm');
    e.setNudge(h.ref, const Nudge(0, -2));
    final moved = labels(const LayoutOptions()).firstWhere((t) => t.text == 'P.M.');
    final before = page.items.whereType<TextItem>().firstWhere((t) => t.text == 'P.M.');
    expect(moved.y, closeTo(before.y - 2, 0.01));
  });

  test('Eigenes Layout pro Ansicht: Partitur und Einzelstimmen getrennt', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, title: 'Band', bars: 40));
    e.addTrack(NewPieceKind.bass);
    e.addTrack(NewPieceKind.leadSheet);
    List<(int, int)> lines(List<PageDisplay> pages) => [
      for (final s in pages.expand((p) => p.systems))
        if (s.track == null || s.track == 0) (s.firstBar, s.lastBar),
    ];
    List<(int, int)> part(int t) => lines(Engraver(e.score, trackIndex: t).layout().pages);
    List<(int, int)> full() => lines(ScoreEngraver(e.score).layout().pages);
    // Gemeinsames Layout (wie früher): ein Umbruch gilt überall
    e.score.masterBars[1] = e.score.masterBars[1].copyWith(breakAfter: 1);
    expect(part(0).first.$2, 1);
    expect(full().first.$2, 1);
    // In der Partitur einen Takt mehr: die Einzelstimmen bleiben
    e.layoutView = 'score';
    final f0 = full();
    e.lineMore(f0[0].$2, f0[1].$2);
    expect(full().first.$2, 2);
    expect(part(0).first.$2, 1);
    expect(part(1).first.$2, 1);
    // Titel nur in der Stimme der zweiten Spur verschieben
    e.layoutView = 'part1';
    e.setNudge(LayoutRef('title'), const Nudge(0, 4));
    expect(e.score.headNudge('part1', 'title'), const Nudge(0, 4));
    expect(e.score.headNudge('part0', 'title'), Nudge.zero);
    expect(e.score.headNudge('score', 'title'), Nudge.zero);
    // Gespeichert und wieder gelesen
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    expect(back.ownLayouts, containsAll(['score', 'part1']));
    expect(back.breakAt('score', 1), -1);
    expect(back.headNudge('part1', 'title'), const Nudge(0, 4));
    // Erste Spur weg: das Layout der zweiten rückt nach
    e.removeTrack(0);
    expect(e.score.headNudge('part0', 'title'), const Nudge(0, 4));
    expect(e.score.ownLayouts.contains('part1'), isFalse);
  });
}

class _Recording implements TextMeasurer {
  _Recording(this.seen);
  final List<String> seen;
  @override
  double width(String text, TextRole role, double size, {bool bold = false, bool italic = false, String? font}) {
    seen.add('${role.name}:$font');
    return text.length * size * 0.56;
  }
}
