import 'package:scrivi_core/scrivi_core.dart';
import 'package:test/test.dart';

String _name(Pitch p) =>
    '${const ['C', 'D', 'E', 'F', 'G', 'A', 'B'][p.step]}${p.alter > 0 ? '#' * p.alter : 'b' * -p.alter}';

void main() {
  test('Tonleitern richtig geschrieben', () {
    List<String> up(int step, int alter, ScaleKind k) =>
        Worksheets.scalePitches(Pitch(step, alter, 3), k, down: false).map(_name).toList();
    expect(up(1, 0, ScaleKind.harmonicMinor), ['D', 'E', 'F', 'G', 'A', 'Bb', 'C#', 'D']);
    expect(up(3, 0, ScaleKind.major), ['F', 'G', 'A', 'Bb', 'C', 'D', 'E', 'F']);
    expect(up(5, 0, ScaleKind.minorPentatonic), ['A', 'C', 'D', 'E', 'G', 'A']);
    expect(up(4, 0, ScaleKind.blues), ['G', 'Bb', 'C', 'C#', 'D', 'F', 'G']);
    // Melodisch Moll abwärts wie natürlich Moll
    final mel = Worksheets.scalePitches(const Pitch(5, 0, 3), ScaleKind.melodicMinor).map(_name).toList();
    expect(mel.sublist(0, 8), ['A', 'B', 'C', 'D', 'E', 'F#', 'G#', 'A']);
    expect(mel.sublist(8), ['G', 'F', 'E', 'D', 'C', 'B', 'A']);
    expect(Worksheets.keyFor(6, 0, ScaleKind.major).fifths, 5);
    expect(Worksheets.keyFor(4, 0, ScaleKind.naturalMinor).fifths, -2); // g-Moll: 2 b
  });

  test('Tonleiter als Stück: Noten mit Tab, Tonart, aufwärts und abwärts', () {
    final s = Worksheets.scale(step: 4, alter: 0, kind: ScaleKind.major, title: 'G-Dur');
    expect(s.info.title, 'G-Dur');
    expect(s.masterBars.first.key.fifths, 1);
    final notes = [
      for (final b in s.tracks.first.bars)
        for (final beat in b.voices.first.beats) ...beat.notes,
    ];
    expect(notes, hasLength(15));
    expect(notes.first.pitch.midi, 43); // tiefes G auf der Gitarre
    expect(notes.every((n) => n.string != null && n.fret != null), isTrue);
    expect(notes[6].pitch.alter, 1); // Fis
  });

  test('Akkorde einer Tonart und Akkordblatt', () {
    expect(Worksheets.diatonicChords(4, 0), ['G', 'Am', 'Bm', 'C', 'D', 'Em', 'F#dim']);
    expect(Worksheets.diatonicChords(5, 0, minor: true, sevenths: true).first, 'Am7');
    final s = Worksheets.chords(['C', 'Am', 'F', 'G7']);
    expect(s.masterBars, hasLength(4));
    final t = s.tracks.first;
    expect(t.chords.values.map((c) => c.name), ['C', 'Am', 'F', 'G7']);
    final first = t.bars.first.voices.first.beats.single;
    expect(first.chordId, 0);
    expect(first.notes.length, greaterThanOrEqualTo(3));
    // Griffbilder stehen oben auf der Seite
    final page = Engraver(s).layout().pages.first;
    expect(page.items.whereType<TextItem>().where((x) => x.text == 'G7'), isNotEmpty);
  });

  test('Leeres Blatt: Zeilen bis zum unteren Rand', () {
    final p = Worksheets.blankPage(kind: BlankKind.tab, title: 'Übung');
    final lines = p.items.whereType<LineItem>().where((l) => l.y1 == l.y2).length;
    expect(lines, greaterThan(6 * 8)); // viele Tab-Zeilen
    expect(p.items.whereType<TextItem>().single.text, 'Übung');
    expect(Worksheets.blankPage(kind: BlankKind.both).items.whereType<GlyphItem>().map((g) => g.name).toSet(), {
      'gClef8vb',
      '6stringTabClef',
    });
  });
}
