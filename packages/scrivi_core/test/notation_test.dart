import 'package:scrivi_core/scrivi_core.dart';
import 'package:test/test.dart';

void main() {
  test('Bindebogen: über die Auswahl, entfernen, im Format, in MusicXML, gezeichnet', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, bars: 3));
    e.duration = const NoteDuration(NoteValue.quarter);
    for (final m in [60, 62, 64, 65, 67, 69]) {
      e.inputHeard(m);
    }
    int paths(Score s) => Engraver(s).layout().pages.expand((p) => p.items).whereType<PathItem>().length;
    final before = paths(e.score);
    e.cursor = const EditCursor();
    for (var k = 0; k < 3; k++) {
      e.moveBeat(1, select: true);
    }
    e.toggleSlur();
    final beats = e.beatsOf(0);
    expect([for (final b in beats) b.slur], [1, 0, 0, 2]);
    expect(paths(e.score), before + 1);
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    expect([for (final b in back.tracks[0].bars[0].voices[0].beats) b.slur], [1, 0, 0, 2]);
    final xml = GpReader.read(MusicXmlWriter.write(e.score));
    expect([for (final b in xml.tracks[0].bars[0].voices[0].beats) b.slur], [1, 0, 0, 2]);
    // Über den Taktstrich: von der letzten Note in Takt 1 zur ersten in Takt 2
    e.anchor = null;
    e.cursor = const EditCursor(beat: 3);
    e.toggleSlur(); // beginnt dort noch keiner (nur Ende) → neuer Bogen zur nächsten Note
    expect(e.beatsOf(0)[3].slur, 3);
    expect(e.beatsOf(1)[0].slur, 2);
    expect(paths(e.score), before + 2);
    e.toggleSlur(); // beginnt am Cursor → weg
    expect(e.beatsOf(0)[3].slur, 2);
    expect(e.beatsOf(1)[0].slur, 0);
    e.cursor = const EditCursor();
    for (var k = 0; k < 3; k++) {
      e.moveBeat(1, select: true);
    }
    e.toggleSlur();
    expect([for (final b in e.beatsOf(0)) b.slur], [0, 0, 0, 0]);
  });

  test('Jazz-Notenschrift: Zeichen aus Petaluma, gespeichert in der Seite', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, bars: 2));
    e.inputHeard(60);
    List<String> names() =>
        Engraver(e.score).layout().pages.expand((p) => p.items).whereType<GlyphItem>().map((g) => g.name).toList();
    expect(names().where((n) => n.startsWith(Glyphs.petalumaPrefix)), isEmpty);
    e.setPageSetup(e.score.pageSetup.copyWith(musicFont: 'petaluma'));
    final pet = names();
    expect(pet, contains('${Glyphs.petalumaPrefix}noteheadBlack'));
    expect(Glyphs.get('${Glyphs.petalumaPrefix}noteheadBlack').path, isNot(Glyphs.get('noteheadBlack').path));
    expect(Glyphs.font, 'bravura');
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    expect(back.pageSetup.musicFont, 'petaluma');
  });

  test('Bindebogen, Gabel und Bending lassen sich im Layout verschieben', () {
    final e = ScoreEditor(ScoreEditor.newScore(bars: 2));
    e.duration = const NoteDuration(NoteValue.quarter);
    for (final m in [52, 55, 57, 59]) {
      e.inputHeard(m);
    }
    e.cursor = const EditCursor();
    e.moveBeat(1, select: true);
    e.toggleSlur();
    e.toggleHairpin(Hairpin.crescendo);
    e.anchor = null;
    PageDisplay page() => Engraver(e.score).layout().pages.first;
    final keys = page().handles.map((h) => h.ref.key).toSet();
    expect(keys, containsAll(['slur', 'hairpin']));
    final h = page().handles.firstWhere((h) => h.ref.key == 'slur');
    final before = page().items.whereType<PathItem>().map((p) => p.commands[2]).toList();
    e.setNudge(h.ref, const Nudge(0, -2));
    final after = page().items.whereType<PathItem>().map((p) => p.commands[2]).toList();
    expect(after.where((y) => !before.contains(y)), isNotEmpty);
    expect(e.score.tracks[0].bars[0].voices[0].beats[0].nudges['slur'], const Nudge(0, -2));
  });

  test('Bending-Kurven: Stufen hoch, zurück, hoch; jeder Bogen mit eigener Beschriftung', () {
    expect(const Bend([BendPoint(0, 0), BendPoint(0.5, 2)]).steps, [0, 2]);
    expect(const Bend([BendPoint(0, 0), BendPoint(0.3, 2), BendPoint(0.6, 2), BendPoint(1, 0)]).steps, [0, 2, 0]);
    expect(
      const Bend([BendPoint(0, 0), BendPoint(0.2, 1), BendPoint(0.4, 2), BendPoint(0.6, 0), BendPoint(1, 2)]).steps,
      [0, 2, 0, 2],
    );
    expect(const Bend([BendPoint(0, 2), BendPoint(1, 0)]).steps, [2, 0]);
    final e = ScoreEditor(ScoreEditor.newScore(bars: 1));
    e.duration = const NoteDuration(NoteValue.half);
    e.inputHeard(67);
    final beats = e.score.tracks[0].bars[0].voices[0].beats;
    beats[0] = beats[0].copyWith(
      notes: [
        beats[0].notes.single.copyWith(
          bend: const Bend([BendPoint(0, 0), BendPoint(0.25, 2), BendPoint(0.5, 0), BendPoint(0.75, 2)]),
        ),
      ],
    );
    final texts = Engraver(e.score).layout().pages.first.items.whereType<TextItem>().map((t) => t.text);
    expect(texts.where((t) => t == 'full'), hasLength(2));
  });

  test('Nur Tab: ganze Note hat ein Zeichen für ihre Länge', () {
    final e = ScoreEditor(ScoreEditor.newScore(bars: 1));
    e.duration = const NoteDuration(NoteValue.whole);
    e.inputHeard(64);
    final names = Engraver(
      e.score,
      options: const LayoutOptions(showNotation: false),
    ).layout().pages.first.items.whereType<GlyphItem>().map((g) => g.name);
    expect(names, contains('noteheadWhole'));
  });

  test('Ausblenden: Pausen, Tempo, Akkord – am Bildschirm grau, beim Drucken weg', () {
    final e = ScoreEditor(ScoreEditor.newScore(kind: NewPieceKind.leadSheet, bars: 2));
    e.duration = const NoteDuration(NoteValue.half);
    e.inputHeard(67);
    e.cursor = const EditCursor();
    e.setChord('G7');
    List<DisplayItem> items({bool screen = false}) =>
        Engraver(e.score, options: LayoutOptions(showHidden: screen)).layout().pages.first.items;
    int rests(List<DisplayItem> it, {bool? ghost}) =>
        it.whereType<GlyphItem>().where((g) => g.name.startsWith('rest') && (ghost == null || g.ghost == ghost)).length;
    final restsBefore = rests(items());
    expect(restsBefore, greaterThan(0));

    // Takt 2 ganz leer: alle Pausen dort ausblenden
    e.cursor = const EditCursor(bar: 1);
    expect(e.hasRests, isTrue);
    e.toggleRestsHidden();
    expect(e.restsHidden, isTrue);
    expect(rests(items()), lessThan(restsBefore));
    expect(rests(items(screen: true), ghost: true), greaterThan(0));
    expect(rests(items(screen: true)), restsBefore);

    // Tempo und Akkord
    final tempo = items().whereType<TextItem>().where((t) => t.role == TextRole.tempo).length;
    e.setHidden(const LayoutRef('tempo', bar: 0), true);
    expect(items().whereType<TextItem>().where((t) => t.role == TextRole.tempo).length, tempo - 1);
    expect(items(screen: true).whereType<TextItem>().where((t) => t.role == TextRole.tempo && t.ghost), hasLength(1));
    final chordRef = const LayoutRef('chord', track: 0, bar: 0, voice: 0, beat: 0);
    expect(items().whereType<TextItem>().any((t) => t.role == TextRole.chord), isTrue);
    e.toggleHidden(chordRef);
    expect(e.isHidden(chordRef), isTrue);
    expect(items().whereType<TextItem>().any((t) => t.role == TextRole.chord), isFalse);
    expect(
      items(screen: true).whereType<TextItem>().where((t) => t.role == TextRole.chord).every((t) => t.ghost),
      isTrue,
    );

    // Kopf: Titel
    e.setScoreInfo(e.score.info.copyWith(title: 'Leer'));
    e.setHidden(const LayoutRef('title'), true);
    expect(items().whereType<TextItem>().any((t) => t.text == 'Leer'), isFalse);
    expect(items(screen: true).whereType<TextItem>().singleWhere((t) => t.text == 'Leer').ghost, isTrue);

    // Gespeichert, und Rückgängig holt alles zurück
    final back = ScriviFormat.decode(ScriviFormat.encode(e.score));
    expect(back.isHidden(chordRef), isTrue);
    expect(back.isHidden(const LayoutRef('tempo', bar: 0)), isTrue);
    expect(back.isHidden(const LayoutRef('title')), isTrue);
    expect(back.tracks[0].bars[1].voices[0].beats.every((b) => b.hidden.contains('rest')), isTrue);
    e.setHidden(const LayoutRef('title'), false);
    expect(e.isHidden(const LayoutRef('title')), isFalse);
    e.undo();
    expect(e.isHidden(const LayoutRef('title')), isTrue);
  });
}
