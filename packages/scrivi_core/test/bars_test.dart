import 'package:scrivi_core/scrivi_core.dart';
import 'package:test/test.dart';

/// Kurzbeschreibung der Schläge eines Takts: Länge und Inhalt.
List<String> _bar(ScoreEditor e, int bar) => [
  for (final b in e.beatsOf(bar)) '${b.duration.length}:${b.isRest ? 'r' : b.notes.map((n) => '${n.fret}').join('+')}',
];

Fraction _sum(ScoreEditor e, int bar) =>
    e.beatsOf(bar).fold(Fraction.zero, (a, b) => b.grace == GraceType.none ? a + b.duration.length : a);

void main() {
  test('Auftakt: kürzen, verlängern, Noten bleiben am Ende des Takts', () {
    final e = ScoreEditor(ScoreEditor.newScore(bars: 3));
    e.cursor = e.cursor.copyWith(string: 5);
    e.setPartial(Fraction(1, 4));
    expect(e.score.masterBars.first.length, Fraction(1, 4));
    expect(_sum(e, 0), Fraction(1, 4));
    e.inputFret(3);
    expect(_bar(e, 0), ['1/4:3']);
    // Ganzer Takt: Pausen kommen an den Anfang
    e.cursor = e.cursor.copyWith(bar: 0, beat: 0);
    e.setPartial(null);
    expect(_sum(e, 0), Fraction(1));
    expect(_bar(e, 0).last, '1/4:3');
    // Wieder Auftakt: die Pausen am Anfang fallen weg
    e.setPartial(Fraction(1, 4));
    expect(_bar(e, 0), ['1/4:3']);
    // Taktnummern: der Auftakt ist Takt 0
    expect(e.score.barNumber(0), 0);
    expect(e.score.barNumber(1), 1);
    // Rückgängig stellt den ganzen Takt wieder her
    e.undo();
    expect(e.score.masterBars.first.partial, isNull);
  });

  test('Auftakt: gespeichert, gespielt, als MusicXML hin und zurück', () {
    final e = ScoreEditor(ScoreEditor.newScore(bars: 2, time: const TimeSignature(3, 4)));
    e.setPartial(Fraction(1, 4));
    final s = e.score;
    final back = GpReader.read(ScriviFormat.encode(s));
    expect(back.masterBars.first.partial, Fraction(1, 4));
    expect(back.masterBars[1].partial, isNull);

    final plan = PlaybackPlan.build(s);
    expect(plan.bars.first.length, closeTo(0.25, 1e-9));
    // Ein Klick im Auftakt (die Drei, unbetont), danach drei pro Takt
    final first = plan.clicks.where((c) => c.time < plan.bars[1].start - 1e-9).toList();
    expect(first.length, 1);
    expect(first.single.accent, isFalse);
    expect(plan.clicks.length, 1 + 3);
    // Einzähler: ein ganzer Takt
    expect(plan.countIn(plan.bars.first).length, 3);

    final xml = MusicXmlWriter.writeString(s);
    expect(xml, contains('<measure number="0" implicit="yes">'));
    final again = GpReader.read(MusicXmlWriter.write(s));
    expect(again.masterBars.first.partial, Fraction(1, 4));
    expect(again.masterBars[1].partial, isNull);
  });

  test('Schlüsselwechsel: ab dem Cursor bis zum nächsten Wechsel, klein gezeichnet, als MusicXML', () {
    final e = ScoreEditor(ScoreEditor.newScore(bars: 4, kind: NewPieceKind.leadSheet));
    expect(e.score.tracks.first.bars.map((b) => b.clef).toSet(), {Clef.treble});
    e.cursor = e.cursor.copyWith(bar: 2);
    e.setClef(Clef.bass);
    expect(e.score.tracks.first.bars.map((b) => b.clef).toList(), [Clef.treble, Clef.treble, Clef.bass, Clef.bass]);
    e.cursor = e.cursor.copyWith(bar: 1);
    e.setClef(Clef.alto);
    // Nur bis zum nächsten Wechsel
    expect(e.score.tracks.first.bars.map((b) => b.clef).toList(), [Clef.treble, Clef.alto, Clef.bass, Clef.bass]);
    expect(e.clefAtCursor, Clef.alto);

    final glyphs = Engraver(
      e.score,
      options: const LayoutOptions(),
    ).layout().pages.expand((p) => p.items).whereType<GlyphItem>().toList();
    // Kleine Schlüssel mitten in der Zeile: C-Schlüssel und F-Schlüssel
    final small = glyphs.where((g) => g.scale < 1 && g.name.contains('Clef')).map((g) => g.name).toList();
    expect(small, containsAll(['cClef', 'fClef']));

    final back = GpReader.read(MusicXmlWriter.write(e.score));
    expect(back.tracks.first.bars.map((b) => b.clef).toList(), [Clef.treble, Clef.alto, Clef.bass, Clef.bass]);
    final again = GpReader.read(ScriviFormat.encode(e.score));
    expect(again.tracks.first.bars[2].clef, Clef.bass);
  });

  test('rit./accel. und a tempo: Abspielen, Format, Takte einfügen und löschen', () {
    final e = ScoreEditor(ScoreEditor.newScore(bars: 4));
    final plain = PlaybackPlan.build(e.score);
    final barSec = plain.bars[1].duration;
    e.cursor = e.cursor.copyWith(bar: 1, beat: 0);
    e.toggleTempoRamp(slower: true);
    expect(e.score.ramps, hasLength(1));
    expect(e.rampAtCursor?.label, 'rit.');
    expect(e.rampAtCursor?.endBar, 2);
    var plan = PlaybackPlan.build(e.score);
    // Takt 1 und 2 werden langsamer, Takt 0 bleibt
    expect(plan.bars[0].duration, closeTo(barSec, 1e-6));
    expect(plan.bars[1].duration, greaterThan(barSec));
    expect(plan.bars[2].duration, greaterThan(plan.bars[1].duration));
    // nach dem rit. ohne a tempo: bleibt langsam
    expect(plan.bars[3].duration, greaterThan(barSec * 1.2));
    // a tempo im letzten Takt: wieder das alte Tempo
    e.cursor = e.cursor.copyWith(bar: 3, beat: 0);
    e.toggleATempo();
    plan = PlaybackPlan.build(e.score);
    expect(plan.bars[3].duration, closeTo(barSec, 1e-6));
    // Stärke ändern
    e.cursor = e.cursor.copyWith(bar: 1, beat: 0);
    e.setRampFactor(0.5);
    expect(e.score.ramps.single.factor, 0.5);
    // Format hin und zurück
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    expect(back.ramps.single.factor, 0.5);
    expect(back.ramps.single.bar, 1);
    expect(back.ramps.single.endBar, 2);
    expect(back.tempos.where((t) => t.aTempo), hasLength(1));
    // Takt davor einfügen verschiebt das rit.
    e.cursor = e.cursor.copyWith(bar: 0, beat: 0);
    e.insertBars(after: false);
    expect(e.score.ramps.single.bar, 2);
    expect(e.score.ramps.single.endBar, 3);
    // nochmals rit. am Cursor im Bereich: entfernt
    e.cursor = e.cursor.copyWith(bar: 2, beat: 0);
    e.toggleTempoRamp(slower: true);
    expect(e.score.ramps, isEmpty);
    e.undo();
    expect(e.score.ramps, hasLength(1));
    // Takte des Bereichs löschen: das rit. verschwindet
    e.anchor = e.cursor.copyWith(bar: 2, beat: 0);
    e.cursor = e.cursor.copyWith(bar: 3, beat: 0);
    e.deleteBars();
    expect(e.score.ramps, isEmpty);
    // accel. wird schneller
    e.cursor = e.cursor.copyWith(bar: 0, beat: 0);
    e.anchor = null;
    e.toggleTempoRamp(slower: false);
    plan = PlaybackPlan.build(e.score);
    expect(plan.bars[1].duration, lessThan(barSec));
  });

  test('Mehrtaktpausen: nur in Einzelstimmen, Formteile trennen, Cursor-Takt bleibt', () {
    final e = ScoreEditor(ScoreEditor.newScore(bars: 12));
    // eine Spur: keine Mehrtaktpausen
    expect(Engraver(e.score).layout().multiRests, isEmpty);
    e.addTrack(NewPieceKind.guitarTab);
    e.track = 0;
    for (final b in [0, 6]) {
      e.cursor = e.cursor.copyWith(bar: b, beat: 0, string: 3);
      e.inputFret(5);
    }
    e.cursor = e.cursor.copyWith(bar: 9, beat: 0);
    e.setSection('B');
    final l = Engraver(e.score).layout();
    expect(l.multiRests, [(1, 5), (7, 8), (9, 11)]);
    // die Markierung kennt jeden Takt
    final box = l.pages.first.systems.first;
    for (var b = 0; b < 12; b++) {
      expect(box.xAt(b, 0), isNotNull, reason: 'Takt $b');
    }
    expect(box.xAt(3, 0)!, greaterThan(box.xAt(2, 0)!));
    // Balken mit Zahl
    final glyphs = l.pages.first.items.whereType<GlyphItem>().map((g) => g.name).toList();
    expect(glyphs, containsAll(['timeSig5', 'timeSig2', 'timeSig3']));
    // Partitur und Endlos-Ansicht: alle Takte einzeln
    expect(ScoreEngraver(e.score).layout().multiRests, isEmpty);
    expect(Engraver(e.score, options: const LayoutOptions(endless: true)).layout().multiRests, isEmpty);
    // der Takt mit dem Cursor bleibt einzeln
    expect(Engraver(e.score, options: const LayoutOptions(keepBar: 3)).layout().multiRests, [
      (1, 2),
      (4, 5),
      (7, 8),
      (9, 11),
    ]);
    // ausgeschaltet
    e.setPageSetup(e.score.pageSetup.copyWith(multiRests: false));
    expect(Engraver(e.score).layout().multiRests, isEmpty);
    expect(ScriviFormat.decode(ScriviFormat.encode(e.score)).pageSetup.multiRests, isFalse);
  });
}
