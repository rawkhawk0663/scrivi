import 'dart:math' as math;

import '../model/chord_library.dart';
import '../model/chord_symbol.dart';
import 'chord_draw.dart';
import '../model/fraction.dart';
import '../model/pitch.dart';
import '../edit/editor.dart';
import '../model/score.dart';
import '../model/text_look.dart';
import '../render/display.dart';
import '../render/glyphs.dart';
import 'shapes.dart';

part 'score_engraver.dart';

/// Seitengrösse und Ränder in Linienabständen. Grundwerte: A4 hoch mit einem
/// Linienabstand von 1,75 mm (7 mm hohes Notensystem).
class LayoutOptions {
  const LayoutOptions({
    this.pageWidth = 120,
    this.pageHeight = 169.7,
    this.marginLeft = 8.5,
    this.marginRight = 8.5,
    this.marginTop = 8,
    this.marginBottom = 9,
    this.showTab = true,
    this.showNotation = true,
    this.tabLineSpacing = 1.5,
    this.systemGap = 3.0,
    this.useLayoutHint = true,
    this.showChordDiagrams = true,
    this.germanNoteNames = false,
    this.endless = false,
    this.transposed = false,
    this.spaceMm = 1.75,
    this.spacing = 1.0,
    this.barsPerLine = 0,
    this.barNumbers = 0,
    this.pageNumbers = 0,
    this.showHidden = false,
    this.keepBar,
  });

  /// Seite nach den Einstellungen des Stücks (Papier, Ränder, Notengrösse, Abstände);
  /// die übrigen Werte (Ansicht, Sprache …) bleiben.
  LayoutOptions withPage(PageSetup p) {
    final (w, h) = p.paperMm;
    final s = p.spaceMm;
    return LayoutOptions(
      pageWidth: w / s,
      pageHeight: h / s,
      marginLeft: p.marginLeft / s,
      marginRight: p.marginRight / s,
      marginTop: p.marginTop / s,
      marginBottom: p.marginBottom / s,
      showTab: showTab,
      showNotation: showNotation,
      tabLineSpacing: tabLineSpacing,
      systemGap: 3.0 * p.lineGap,
      useLayoutHint: useLayoutHint,
      showChordDiagrams: showChordDiagrams,
      germanNoteNames: germanNoteNames,
      endless: endless,
      transposed: transposed,
      spaceMm: s,
      spacing: p.spacing,
      barsPerLine: p.barsPerLine,
      barNumbers: p.barNumbers,
      pageNumbers: p.pageNumbers,
      showHidden: showHidden,
      keepBar: keepBar,
    );
  }

  /// Takt, der nie in einer Mehrtaktpause verschwindet (am Bildschirm: der Takt mit dem Cursor).
  final int? keepBar;

  /// Ausgeblendete Elemente grau zeigen (am Bildschirm); ohne fehlen sie ganz (Drucken, Exportieren).
  final bool showHidden;

  /// Abstand zweier Notenlinien auf dem Papier (mm).
  final double spaceMm;

  /// Notenabstand (1 = normal, kleiner = enger).
  final double spacing;

  /// Takte pro Zeile (0 = automatisch, sonst fest).
  final int barsPerLine;

  /// Taktnummern: 0 am Zeilenanfang, 1 alle 5 Takte, 2 bei jedem Takt, 3 keine.
  final int barNumbers;

  /// Seitenzahlen: 0 unten rechts, 1 unten in der Mitte, 2 aussen, 3 keine.
  final int pageNumbers;

  final double pageWidth;
  final double pageHeight;
  final double marginLeft;
  final double marginRight;
  final double marginTop;
  final double marginBottom;

  /// Tabulatur unter den Noten zeigen (nur bei Saiteninstrumenten).
  final bool showTab;

  /// Notenzeile zeigen. Ohne sie (bei Saiteninstrumenten) steht der Rhythmus
  /// als Hälse und Balken unter der Tabulatur.
  final bool showNotation;
  final double tabLineSpacing;

  /// Mindestabstand zwischen zwei Zeilen.
  final double systemGap;

  /// Takte pro Zeile aus der Datei übernehmen, wo sie passen.
  final bool useLayoutHint;

  /// Griffbilder der verwendeten Akkorde oben auf der ersten Seite.
  final bool showChordDiagrams;

  /// Deutsche Notennamen für Saiten (H statt B, B statt B♭).
  final bool germanNoteNames;

  /// Alle Takte in einer einzigen langen Zeile (ohne Titel), die Seite ist
  /// so breit wie nötig. Zum waagrechten Durchblättern beim Schreiben.
  final bool endless;

  /// Transponierende Instrumente so zeigen, wie die Musiker sie lesen
  /// (`Track.instrumentKey`), statt klingend.
  final bool transposed;

  /// Abstand der Takte in der Endlos-Zeile (1 = so eng wie möglich).
  static const endlessSpacing = 1.25;

  double get contentWidth => pageWidth - marginLeft - marginRight;
}

/// Ergebnis des Notensatzes: die Seiten.
class ScoreLayout {
  ScoreLayout(this.pages, {this.multiRests = const []});
  final List<PageDisplay> pages;

  /// Zu Mehrtaktpausen zusammengefasste Takte (erster, letzter).
  final List<(int, int)> multiRests;
}

// Linienstärken aus der Schrift (Linienabstände).
final double _staffLineT = Glyphs.engraving('staffLineThickness', 0.13);
// Hälse etwas kräftiger als der Grundwert: am Bildschirm besser lesbar.
final double _stemT = Glyphs.engraving('stemThickness', 0.12) + 0.02;
final double _beamT = Glyphs.engraving('beamThickness', 0.5);
final double _beamGap = Glyphs.engraving('beamSpacing', 0.25);
final double _ledgerT = Glyphs.engraving('legerLineThickness', 0.16);
final double _ledgerExt = Glyphs.engraving('legerLineExtension', 0.4);
final double _thinT = Glyphs.engraving('thinBarlineThickness', 0.16);
final double _thickT = Glyphs.engraving('thickBarlineThickness', 0.5);
final double _barSep = Glyphs.engraving('barlineSeparation', 0.4);

// Schriftgrössen (Linienabstände)
const _tabSize = 1.25;
const _smallSize = 1.0;
const _techniqueSize = 1.1;
const _fingerScale = 0.78;

// Vorschlagsnoten: Grösse und Abstand
const _graceScale = 0.65;
const _graceStep = 1.4;

class _Head {
  _Head(this.note, this.y, this.glyph);
  final Note? note;
  final double y;
  final String glyph;
  double dx = 0;
  String? accidental;
  double accX = 0;

  /// Vorzeichen zur Erinnerung: in Klammern.
  bool courtesy = false;

  /// Lage des Fingersatzes der Greifhand links vom Kopf (relativ zur Spalte).
  double fingerX = 0;

  double get width => Glyphs.get(glyph).right;
}

/// Breite der Pfeile eines Bendings (wie `_bendCurve`).
double _bendWidth(Bend b) {
  final s = b.steps;
  var w = s.isNotEmpty && s.first > 0.01 ? 0.3 : 0.1;
  for (var i = 1; i < s.length; i++) {
    w += (s[i] > s[i - 1] ? 1.4 : 1.2) + 0.1;
  }
  return w;
}

class _Tie {
  _Tie(this.from, this.fromHead, this.to, this.toHead);
  final _Ev from;
  final _Head fromHead;
  final _Ev to;
  final _Head toHead;
}

class _Ev {
  _Ev(this.beat, this.voice, this.bar, this.onset, this.voiceCount);
  final Beat beat;
  final int voice;
  final int bar;
  final Fraction onset;
  final int voiceCount;
  late _Col col;
  final heads = <_Head>[];
  bool stemUp = true;
  bool hasStem = false;
  _BeamGroup? beam;
  double stemBase = 0;
  double stemTip = 0;
  bool fullBarRest = false;
  bool showDynamic = false;
  final tiesOut = <_Tie>[];
  final tiesIn = <_Tie>[];
  _Ev? nextInVoice;

  /// Bindebogen von hier bis [slurTo] (in derselben Stimme).
  _Ev? slurTo;
  _Ev? slurFrom;

  /// Vorschlagsnoten vor diesem Schlag.
  final graces = <Beat>[];

  double get x => col.x;
  bool get isRest => beat.isRest;
  NoteValue get value => beat.duration.value;
  double get headW => heads.isEmpty ? 1.18 : heads.map((h) => h.width).reduce(math.max);
  double get top => heads.map((h) => h.y).reduce(math.min);
  double get bottom => heads.map((h) => h.y).reduce(math.max);

  /// x-Mitte des Hals (relativ zur Spalte).
  double get stemDx {
    if (heads.isEmpty) return 0;
    final w = heads.first.width;
    final slashUp = beat.slashed ? Glyphs.get(heads.first.glyph).anchors['stemUpSE']?.x ?? w : w;
    return stemUp ? slashUp - _stemT / 2 : _stemT / 2;
  }

  double get stemX => x + stemDx;
}

class _Col {
  _Col(this.onset);
  final Fraction onset;
  final evs = <_Ev>[];
  double accW = 0;

  /// Platz für Vorschlagsnoten ganz links in der Spalte (Teil von [accW]).
  double graceW = 0;
  double minW = 1.6;
  double spring = 0;
  double x = 0;

  double get natural => accW + math.max(spring, minW);
}

class _BeamGroup {
  _BeamGroup(this.evs, this.up);
  final List<_Ev> evs;
  final bool up;
}

class _Meas {
  _Meas(this.index, this.mb, this.bar);
  final int index;
  final MasterBar mb;
  final Bar bar;
  final cols = <_Col>[];
  final voices = <List<_Ev>>[];
  final beams = <_BeamGroup>[];
  bool keyChange = false;
  bool timeChange = false;

  /// Schlüsselwechsel am Anfang dieses Takts (nicht am Zeilenanfang gezeichnet, dort steht ohnehin der Schlüssel).
  bool clefChange = false;

  /// Wiederholungszeichen statt Noten (siehe [Bar.simile]).
  int simile = 0;

  /// Mehrtaktpause: so viele leere Takte ab [index] in einem (1 = gewöhnlicher Takt).
  int count = 1;

  /// Letzter Takt, den dieser Takt zeigt.
  int get lastIndex => index + count - 1;

  /// Taktart-Grundlage des letzten gezeigten Takts (Taktstrich, Wiederholung am Ende).
  late MasterBar lastMb = mb;
  double padL = 1.1;
  double padR = 0.5;
  double x = 0;
  double w = 0;

  /// Breite für Tonart-/Taktartwechsel mitten in der Zeile.
  double changeW = 0;

  double get colSum => cols.fold(0.0, (s, c) => s + c.natural);
  bool get empty => cols.isEmpty;
}

/// Eine Zeile auf ihrer Seite: wo ihre Zeichen in den Listen der Seite beginnen (für „Seiten füllen“).
class _Placed {
  _Placed(this.page, this.items, this.handles, this.boxes);
  final PageDisplay page;
  final int items, handles, boxes;
  double bottom = 0;
}

class _System {
  _System(this.measures);
  final List<_Meas> measures;
  double header = 0;
  bool first = false;
  double x0 = 0;
  double x1 = 0;
}

/// Setzt eine Spur eines Stücks als Noten mit Tabulatur auf Seiten.
class Engraver {
  Engraver(
    this.score, {
    this.trackIndex = 0,
    LayoutOptions options = const LayoutOptions(),
    TextMeasurer measurer = const ApproxTextMeasurer(),
  }) : options = options.withPage(score.pageSetup),
       measurer = FontMeasurer.of(measurer, score.pageSetup.fonts);

  final Score score;
  final int trackIndex;
  final LayoutOptions options;
  final TextMeasurer measurer;

  /// Grösse der Texte nach „Seite einrichten“ (Texte: Punkt, sonst Grösse der Gruppe).
  late final double _lyricsSz = _st('lyrics').size;
  late final double _textSz = _st('text').size;

  /// Aussehen eines Textes [kind] (Seite einrichten → Texte), [own] = Angaben am Element.
  TextStyleSp _st(String kind, {TextLook? own, double? size, bool? bold, bool? italic}) =>
      score.pageSetup.styleOf(kind, own: own, fallback: size, bold: bold, italic: italic);

  /// Text im Aussehen der Textart [kind].
  TextItem _ti(
    String kind,
    String text,
    double x,
    double y,
    TextRole role, {
    TextAlign align = TextAlign.left,
    TextLook? own,
    double? size,
    bool? bold,
    bool? italic,
  }) {
    final s = _st(kind, own: own, size: size, bold: bold, italic: italic);
    return TextItem(text, x, y, role, s.size, align: align, bold: s.bold, italic: s.italic, underline: s.underline);
  }

  /// Breite eines Textes im Aussehen von [kind].
  double _tw(String kind, String text, TextRole role, {TextLook? own, double? size, bool? bold, bool? italic}) {
    final s = _st(kind, own: own, size: size, bold: bold, italic: italic);
    return measurer.width(text, role, s.size, bold: s.bold, italic: s.italic);
  }

  /// Neue Seite mit den gewählten Schriften.
  PageDisplay _newPage(double w, double h) => PageDisplay(w, h, spaceMm: options.spaceMm, fonts: score.pageSetup.fonts);

  late final Track _track = score.tracks[trackIndex];

  /// Teil einer Partitur (alle Spuren untereinander): ohne eigenen Kopf.
  bool _inScore = false;

  /// Ansicht, deren Layout gilt: 'score' (Partitur) oder 'part0', 'part1' … (Einzelstimme dieser Spur).
  String get _view => _inScore ? 'score' : 'part$trackIndex';

  /// Oberste Zeile der Partitur: nur dort Formteile, Tempo, Häuser, Sprünge, Taktnummern.
  bool _topStaff = true;
  late final bool _tab = (options.showTab || !options.showNotation) && _track.staff.isStringed;

  /// Nur Tabulatur, mit Rhythmus darunter.
  late final bool _tabOnly = _tab && !options.showNotation;
  final _measures = <_Meas>[];

  /// Seiten setzen (mit der Notenschrift des Stücks, siehe [PageSetup.musicFont]).
  ScoreLayout layout() => Glyphs.withFont(score.pageSetup.musicFont, _layout);

  ScoreLayout _layout() {
    if (score.tracks.isEmpty) {
      return ScoreLayout([_newPage(options.pageWidth, options.pageHeight)]);
    }
    _build();
    if (options.endless) return _endlessLayout();
    final systems = _breakSystems();
    return _paginate(systems);
  }

  // ───────────────────────── Vorbereitung ─────────────────────────

  void _build() {
    KeySignature? prevKey;
    TimeSignature? prevTime;
    Clef? prevClef;
    final seqs = <int, List<_Ev>>{};
    for (var i = 0; i < score.masterBars.length; i++) {
      final mb = score.masterBars[i];
      final full = i < _track.bars.length ? _track.bars[i] : Bar(clef: Clef.treble, voices: []);
      // Wiederholungszeichen: die Noten bleiben fürs Abspielen, gezeigt wird das Zeichen
      final bar = full.simile != 0 ? Bar(clef: full.clef, voices: []) : full;
      final m = _Meas(i, mb, bar)..simile = full.simile;
      // Ohne Notenzeile gibt es keine Tonart.
      m.keyChange = !_tabOnly && prevKey != null && prevKey != _keyOf(mb);
      m.timeChange = prevTime != null && prevTime != mb.time;
      m.clefChange = !_tabOnly && prevClef != null && prevClef != full.clef;
      prevKey = _keyOf(mb);
      prevTime = mb.time;
      prevClef = full.clef;
      final cols = <Fraction, _Col>{};
      final shown = bar.shownVoiceCount;
      for (var v = 0; v < shown; v++) {
        var onset = Fraction.zero;
        final list = <_Ev>[];
        final pendingGraces = <Beat>[];
        for (final b in bar.voices[v].beats) {
          // Vorschlagsnoten nehmen keine Zeit: sie hängen am nächsten Schlag.
          if (b.grace != GraceType.none) {
            if (b.notes.isNotEmpty) pendingGraces.add(b);
            continue;
          }
          final e = _Ev(b, v, i, onset, shown);
          e.graces.addAll(pendingGraces);
          pendingGraces.clear();
          final col = cols.putIfAbsent(onset, () => _Col(onset));
          col.evs.add(e);
          e.col = col;
          list.add(e);
          (seqs[v] ??= []).add(e);
          onset = onset + b.duration.length;
        }
        if (list.length == 1 &&
            list.first.isRest &&
            (list.first.beat.duration.length >= mb.length || list.first.value == NoteValue.whole)) {
          list.first.fullBarRest = true;
        }
        m.voices.add(list);
      }
      m.cols.addAll(cols.values.toList()..sort((a, b) => a.onset.compareTo(b.onset)));
      _prepareNotation(m);
      _measures.add(m);
    }
    // Reihenfolge pro Stimme über alle Takte: für Haltebögen, Legato, Slides.
    for (final seq in seqs.values) {
      for (var k = 0; k + 1 < seq.length; k++) {
        seq[k].nextInVoice = seq[k + 1];
      }
      _linkTies(seq);
      _linkSlurs(seq);
    }
    _markDynamics(seqs[0] ?? const []);
    if (_multiRestsOn) _mergeRests();
    for (final m in _measures) {
      _spaceMeasure(m);
    }
  }

  /// Mehrtaktpausen nur in Einzelstimmen (Stück mit mehreren Spuren), nicht in der Endlos-Ansicht.
  bool get _multiRestsOn => !_inScore && !options.endless && score.tracks.length > 1 && score.pageSetup.multiRests;

  final _multiRests = <(int, int)>[];

  /// Takt ohne Töne und ohne Zeichen, der in einer Mehrtaktpause aufgehen darf.
  bool _plainRest(_Meas m) {
    if (m.simile != 0 || m.index == options.keepBar) return false;
    final mb = m.mb;
    if (mb.endings.isNotEmpty || mb.directions.isNotEmpty || mb.hasRepeatEnd || mb.doubleBar || mb.freeTime) {
      return false;
    }
    if (score.ramps.any((r) => m.index >= r.bar && m.index <= r.endBar)) return false;
    for (final v in m.voices) {
      for (final ev in v) {
        final b = ev.beat;
        if (!ev.isRest ||
            b.chordId != null ||
            b.text != null ||
            b.lyrics.isNotEmpty ||
            b.fermata ||
            b.hairpin != Hairpin.none ||
            b.pedal != 0 ||
            b.ottava != 0 ||
            b.slur != 0 ||
            b.hidden.contains('rest')) {
          return false;
        }
      }
    }
    return true;
  }

  /// Darf [m] an den Takt davor angehängt werden (nichts beginnt neu)?
  bool _continuesRest(_Meas m) =>
      !m.keyChange &&
      !m.timeChange &&
      !m.clefChange &&
      !m.mb.repeatStart &&
      m.mb.section == null &&
      m.mb.swing == score.masterBars[m.index - 1].swing &&
      !score.tempos.any((t) => t.bar == m.index) &&
      score.breakAt(_view, m.index - 1) < 1;

  /// Leere Takte hintereinander zu einem Takt mit Balken und Zahl zusammenfassen.
  void _mergeRests() {
    final out = <_Meas>[];
    var i = 0;
    while (i < _measures.length) {
      final m = _measures[i];
      var n = 1;
      if (_plainRest(m)) {
        while (i + n < _measures.length && _plainRest(_measures[i + n]) && _continuesRest(_measures[i + n])) {
          n++;
        }
      }
      if (n >= 2) {
        m
          ..count = n
          ..lastMb = _measures[i + n - 1].mb
          ..voices.clear()
          ..cols.clear()
          ..beams.clear();
        _multiRests.add((m.index, m.lastIndex));
      }
      out.add(m);
      i += n;
    }
    _measures
      ..clear()
      ..addAll(out);
  }

  int _topDiatonic(Clef c) => switch (c) {
    Clef.bass => 26,
    Clef.alto => 32,
    Clef.tenor => 30,
    _ => 38,
  };

  String _headGlyph(Beat b, Note? n) {
    final v = b.duration.value;
    if (b.slashed) {
      return switch (v) {
        NoteValue.whole || NoteValue.doubleWhole => 'noteheadSlashWhiteWhole',
        NoteValue.half => 'noteheadSlashWhiteHalf',
        _ => 'noteheadSlashHorizontalEnds',
      };
    }
    final dead = n?.dead ?? false;
    final harm = (n?.harmonic ?? false) && n!.harmonicType == 0;
    return switch (v) {
      NoteValue.doubleWhole => dead ? 'noteheadXWhole' : 'noteheadDoubleWhole',
      NoteValue.whole => dead ? 'noteheadXWhole' : (harm ? 'noteheadDiamondWhole' : 'noteheadWhole'),
      NoteValue.half => dead ? 'noteheadXHalf' : (harm ? 'noteheadDiamondHalf' : 'noteheadHalf'),
      _ => dead ? 'noteheadXBlack' : (harm ? 'noteheadDiamondBlack' : 'noteheadBlack'),
    };
  }

  /// Köpfe, Vorzeichen, Halsrichtung und Balkengruppen eines Takts.
  void _prepareNotation(_Meas m) {
    final top = _topDiatonic(m.bar.clef);
    for (final voice in m.voices) {
      for (final e in voice) {
        if (e.isRest) continue;
        if (e.beat.slashed) {
          e.heads.add(_Head(null, 2, _headGlyph(e.beat, null)));
        } else if (_drums) {
          for (final n in e.beat.notes) {
            final (y, cross) = _drumPosition(n.pitch.midi);
            final v = e.beat.duration.value;
            final glyph = !cross
                ? _headGlyph(e.beat, n)
                : (v == NoteValue.whole || v == NoteValue.doubleWhole
                      ? 'noteheadXWhole'
                      : (v == NoteValue.half ? 'noteheadXHalf' : 'noteheadXBlack'));
            e.heads.add(_Head(n, y, glyph));
          }
          e.heads.sort((a, b) => a.y.compareTo(b.y));
        } else {
          for (final n in e.beat.notes) {
            e.heads.add(_Head(n, (top - _shown(n, m.index).diatonic + 7 * e.beat.ottava) / 2, _headGlyph(e.beat, n)));
          }
          e.heads.sort((a, b) => a.y.compareTo(b.y));
        }
        final v = e.value;
        e.hasStem = e.beat.slashed ? v.hasFlag : v.log2 >= 1;
      }
    }
    // Vorzeichen: Stand pro Stammton und Oktave, ausgehend von der Tonart.
    final state = <int, int>{};
    for (final c in m.cols) {
      for (final e in c.evs) {
        for (final h in e.heads) {
          final n = h.note;
          if (n == null || _drums) continue;
          final p = _shown(n, m.index);
          final key = p.diatonic - 7 * e.beat.ottava;
          final current = state[key] ?? _keyOf(m.mb).alterFor(p.step);
          if (n.tieDestination) {
            state[key] = p.alter;
            continue;
          }
          if (p.alter != current || n.courtesy) {
            h.accidental = switch (p.alter) {
              -2 => 'accidentalDoubleFlat',
              -1 => 'accidentalFlat',
              1 => 'accidentalSharp',
              2 => 'accidentalDoubleSharp',
              _ => 'accidentalNatural',
            };
            h.courtesy = n.courtesy;
            state[key] = p.alter;
          }
        }
      }
    }
    // Balkengruppen und Halsrichtung
    for (final voice in m.voices) {
      final groups = _beamGroups(voice, m.mb.time);
      for (final g in groups) {
        final up = _stemDirection(g, voice.first.voiceCount);
        for (final e in g) {
          e.stemUp = up;
        }
        if (g.length > 1) {
          final bg = _BeamGroup(g, up);
          m.beams.add(bg);
          for (final e in g) {
            e.beam = bg;
          }
        }
      }
    }
    // Sekunden im Akkord: abwechselnd auf die andere Seite des Halses.
    for (final voice in m.voices) {
      for (final e in voice) {
        if (e.heads.length < 2) continue;
        final w = e.heads.first.width - _stemT;
        if (e.stemUp) {
          // von unten nach oben: bei Sekunde rechts daneben
          var prevDisplaced = false;
          for (var k = e.heads.length - 2; k >= 0; k--) {
            final h = e.heads[k], below = e.heads[k + 1];
            if ((below.y - h.y) < 0.75 && !prevDisplaced) {
              h.dx = w;
              prevDisplaced = true;
            } else {
              prevDisplaced = false;
            }
          }
        } else {
          var prevDisplaced = false;
          for (var k = 1; k < e.heads.length; k++) {
            final h = e.heads[k], above = e.heads[k - 1];
            if ((h.y - above.y) < 0.75 && !prevDisplaced) {
              h.dx = -w;
              prevDisplaced = true;
            } else {
              prevDisplaced = false;
            }
          }
        }
      }
    }
    // Stellung der Vorzeichen (von oben nach unten, versetzt bei Platzmangel)
    for (final c in m.cols) {
      var maxW = 0.0;
      for (final e in c.evs) {
        final withAcc = e.heads.where((h) => h.accidental != null).toList();
        final minDx = e.heads.isEmpty ? 0.0 : e.heads.map((h) => h.dx).reduce(math.min);
        final columns = <List<_Head>>[];
        for (final h in withAcc) {
          var placed = false;
          for (var k = 0; k < columns.length && !placed; k++) {
            if (columns[k].every((o) => (o.y - h.y).abs() >= 3)) {
              columns[k].add(h);
              placed = true;
              _setAccX(h, minDx, k);
            }
          }
          if (!placed) {
            columns.add([h]);
            _setAccX(h, minDx, columns.length - 1);
          }
          maxW = math.max(maxW, -h.accX + (h.courtesy ? _parenL + 0.05 : 0));
        }
        // Fingersatz der Greifhand: links vom Kopf bzw. vom Vorzeichen
        for (final h in e.heads) {
          final f = h.note?.leftFinger ?? 0;
          if (f == 0) continue;
          final left = h.accidental != null ? h.accX - (h.courtesy ? _parenL + 0.05 : 0) : minDx;
          h.fingerX = left - 0.2 - Glyphs.get(_leftFingerGlyph(f)).right * _fingerScale;
          maxW = math.max(maxW, -h.fingerX);
        }
      }
      final graces = c.evs.fold(0, (m, e) => e.graces.length > m ? e.graces.length : m);
      c.graceW = graces == 0 ? 0 : graces * _graceStep + 0.5;
      c.accW = maxW + c.graceW;
    }
  }

  static String _leftFingerGlyph(int f) => f == 5 ? 'fingeringTUpper' : 'fingering$f';
  static String _rightFingerGlyph(int f) => switch (f) {
    1 => 'fingeringPLower',
    2 => 'fingeringILower',
    3 => 'fingeringMLower',
    4 => 'fingeringALower',
    _ => 'fingeringCLower',
  };

  static final double _parenL = Glyphs.get('accidentalParensLeft').right;
  static final double _parenR = Glyphs.get('accidentalParensRight').right;

  void _setAccX(_Head h, double minDx, int column) {
    final w = Glyphs.get(h.accidental!).right;
    final extra = h.courtesy ? _parenR + 0.05 : 0.0;
    h.accX = minDx - 0.22 - extra - w - column * (1.05 + (h.courtesy ? _parenL + _parenR : 0));
  }

  /// Balkengruppen: zusammen, was in denselben Schlag (bzw. dieselbe Takthälfte) fällt.
  List<List<_Ev>> _beamGroups(List<_Ev> voice, TimeSignature time) {
    final groups = <List<_Ev>>[];
    Fraction span(Fraction onset) {
      if (time.compound) return Fraction(3, 8);
      final beat = Fraction(1, time.beatType);
      if (time.beats == 4 && time.beatType == 4) {
        // Achtel in Takthälften, sobald Sechzehntel darin sind pro Schlag.
        final half = onset < Fraction(1, 2) ? 0 : 1;
        final hasShort = voice.any((e) => !e.isRest && e.value.log2 >= 4 && (e.onset < Fraction(1, 2) ? 0 : 1) == half);
        return hasShort ? beat : Fraction(1, 2);
      }
      return beat;
    }

    List<_Ev>? current;
    int? currentSlot;
    for (final e in voice) {
      final beamable = !e.isRest && e.value.hasFlag;
      if (!beamable) {
        current = null;
        if (!e.isRest) groups.add([e]);
        continue;
      }
      final s = span(e.onset);
      final slot = (e.onset / s).toDouble().floor();
      if (current != null && slot == currentSlot && e.beat.slashed == current.first.beat.slashed) {
        current.add(e);
      } else {
        current = [e];
        currentSlot = slot;
        groups.add(current);
      }
    }
    return groups;
  }

  bool _stemDirection(List<_Ev> g, int voiceCount) {
    final voice = g.first.voice;
    if (voiceCount > 1) return voice.isEven;
    if (_drums) return true;
    var minY = double.infinity, maxY = -double.infinity;
    for (final e in g) {
      for (final h in e.heads) {
        minY = math.min(minY, h.y);
        maxY = math.max(maxY, h.y);
      }
    }
    if (minY == double.infinity) return true;
    // Weiter unten als oben von der Mittellinie → Hals nach oben.
    return (maxY - 2) > (2 - minY);
  }

  void _linkSlurs(List<_Ev> seq) {
    _Ev? open;
    for (final e in seq) {
      final s = e.beat.slur;
      if (s & 2 != 0 && open != null && open != e) {
        open.slurTo = e;
        e.slurFrom = open;
        open = null;
      }
      if (s & 1 != 0) open = e;
    }
  }

  void _linkTies(List<_Ev> seq) {
    for (var k = 0; k < seq.length; k++) {
      final e = seq[k];
      for (final h in e.heads) {
        final n = h.note;
        if (n == null || !n.tieOrigin) continue;
        final next = e.nextInVoice;
        if (next == null) continue;
        for (final h2 in next.heads) {
          final n2 = h2.note;
          if (n2 != null && n2.tieDestination && n2.pitch.midi == n.pitch.midi) {
            final t = _Tie(e, h, next, h2);
            e.tiesOut.add(t);
            next.tiesIn.add(t);
            break;
          }
        }
      }
    }
  }

  void _markDynamics(List<_Ev> seq) {
    var prev = Dynamic.mf;
    for (final e in seq) {
      final d = e.beat.dynamic;
      if (d == null || e.isRest) continue;
      if (d != prev) e.showDynamic = true;
      prev = d;
    }
  }

  double _springFor(Fraction d) {
    final q = d.toDouble() * 4;
    if (q <= 0) return 1.6 * options.spacing;
    return math.max(1.6, 3.0 * math.pow(q, 0.6).toDouble()) * options.spacing;
  }

  void _spaceMeasure(_Meas m) {
    final end = m.mb.length;
    for (var k = 0; k < m.cols.length; k++) {
      final c = m.cols[k];
      final next = k + 1 < m.cols.length ? m.cols[k + 1].onset : end;
      var delta = next - c.onset;
      if (delta <= Fraction.zero) delta = Fraction(1, 16);
      c.spring = _springFor(delta);
      var minW = 1.6;
      for (final e in c.evs) {
        var w = e.headW + 0.5;
        if (e.heads.any((h) => h.dx > 0)) w += e.heads.first.width;
        w += e.beat.duration.dots * 0.55;
        if (!e.isRest && e.hasStem && e.beam == null && e.value.hasFlag && e.stemUp) w += 0.9;
        if (_tab && !e.beat.slashed) {
          for (final n in e.beat.notes) {
            if (n.fret == null) continue;
            final tw = measurer.width(_fretText(n, false), TextRole.tab, _tabSize) + 0.7;
            w = math.max(w, tw);
            // Bending: Platz für alle seine Pfeile, damit die Beschriftungen nicht an die nächste Note stossen
            final b = n.bend;
            if (b != null && b.maxSemitones > 0) w = math.max(w, tw / 2 + _bendWidth(b) + 0.9);
          }
        }
        if (e.beat.chordId != null) {
          // Akkordnamen brauchen ihre ganze Breite, sonst rutschen sie von ihrer Note weg.
          w = math.max(w, _chordWidth(_chordParts(e.beat.chordId!), e.beat.looks['chord']) + 0.5);
          if (_inlineDiagrams) w = math.max(w, (_track.staff.stringCount - 1) * _inlineSs + 1.6);
        }
        if (e.beat.lyrics.isNotEmpty) {
          // Alle Strophen: die längste Silbe bestimmt den Platz
          for (final l in e.beat.lyrics) {
            w = math.max(w, _tw('lyrics', l, TextRole.lyrics, own: e.beat.looks['lyrics']) + 0.6);
          }
        }
        minW = math.max(minW, w);
      }
      c.minW = minW;
    }
    m.padL = 1.1 + (m.mb.repeatStart ? 1.5 : 0);
    m.padR = 0.5 + (m.mb.hasRepeatEnd ? 1.5 : 0);
    if (m.empty) m.padL += 0;
  }

  // ───────────────────────── Zeilen ─────────────────────────

  double _keyWidth(KeySignature k) => _drums ? 0 : k.fifths.abs() * 1.0 + (k.fifths == 0 ? 0 : 0.6);

  /// Schlagzeug: eigene Lage der Instrumente, keine Tonart, keine Vorzeichen.
  late final bool _drums = _track.percussion;

  /// Zusätzliche Verschiebung in der Ansicht „transponiert“.
  late final int _viewShift = options.transposed ? _track.instrumentKey : 0;

  /// Tonart des Takts, wie sie für diese Spur erscheint.
  KeySignature _keyOf(MasterBar mb) => mb.key.transposed(_viewShift);

  /// Geschriebene Tonhöhe einer Note im Takt [bar].
  Pitch _shown(Note n, int bar) {
    final p = n.shownFor(_track.transposeSemitones);
    if (_viewShift == 0) return p;
    return p.transposedBy(_viewShift, fifths: _keyOf(score.masterBars[bar]).fifths);
  }

  /// Lage (Linienabstände unter der obersten Linie) und Kopf eines Schlagzeug-Tons.
  static (double, bool) _drumPosition(int key) => switch (key) {
    35 || 36 => (3.5, false), // Bassdrum
    37 => (1.5, true), // Rimshot
    38 || 40 => (1.5, false), // Snare
    39 => (1.5, true), // Klatschen
    41 => (3.0, false), // Standtom tief
    43 => (2.5, false), // Standtom
    45 || 47 => (1.0, false), // mittleres Tom
    48 || 50 => (0.5, false), // hohes Tom
    42 => (-0.5, true), // Hi-Hat zu
    44 => (4.5, true), // Hi-Hat mit dem Fuss
    46 => (-0.5, true), // Hi-Hat offen
    49 || 57 || 52 || 55 => (-1.0, true), // Crash, China, Splash
    51 || 59 || 53 => (0.0, true), // Ride
    54 || 56 => (0.5, true), // Tamburin, Kuhglocke
    _ => (1.5, false),
  };
  double _timeWidth(TimeSignature t) => math.max(t.beats.toString().length, t.beatType.toString().length) * 1.8 + 1.0;

  double _headerWidth(_Meas m, bool firstSystem) {
    var w = 0.8 + 2.7 + 0.9;
    if (_tabOnly) w += math.max(0.0, _tabClefWidth - 2.7);
    if (!_tabOnly) w += _keyWidth(_keyOf(m.mb));
    if (firstSystem || m.timeChange) w += _timeWidth(m.mb.time);
    return w;
  }

  /// Breite der Wechsel am Anfang eines Takts mitten in der Zeile (Schlüssel, Tonart, Taktart).
  double _changeWidth(_Meas m) =>
      (m.clefChange ? _clefChangeWidth : 0) +
      (m.keyChange ? _keyWidth(_keyOf(m.mb)) + 0.4 : 0) +
      (m.timeChange ? _timeWidth(m.mb.time) : 0);

  static const _clefChangeWidth = 2.6;

  /// Federbreite eines Takts ohne Schläge (Mehrtaktpausen etwas breiter).
  double _emptyW(_Meas m) => !m.empty ? 0 : (m.count > 1 ? 10 : 6);

  double _measureNatural(_Meas m, bool atStart) {
    var w = m.padL + m.padR + m.colSum;
    w += _emptyW(m);
    if (!atStart) w += _changeWidth(m);
    return w;
  }

  List<_System> _breakSystems() {
    final avail = options.contentWidth;
    final systems = <_System>[];
    final hint = options.barsPerLine > 0
        ? [options.barsPerLine]
        : (options.useLayoutHint && _multiRests.isEmpty ? _track.layoutHint : null);
    var i = 0;
    var hintIndex = 0;
    while (i < _measures.length) {
      final first = systems.isEmpty;
      var header = _headerWidth(_measures[i], first);
      int count;
      if (hint != null && hint.isNotEmpty) {
        final want = hint.length == 1 ? hint.first : (hintIndex < hint.length ? hint[hintIndex] : 0);
        count = want > 0 ? want : 0;
        hintIndex++;
      } else {
        count = 0;
      }
      if (count > 0) {
        count = math.min(count, _measures.length - i);
        // Von Hand gesetzte Umbrüche gehen vor
        for (var k = 0; k < count; k++) {
          if (score.breakAt(_view, _measures[i + k].lastIndex) >= 1) {
            count = k + 1;
            break;
          }
        }
        while (i + count < _measures.length && score.breakAt(_view, _measures[i + count - 1].lastIndex) == -1) {
          count++;
        }
        // Passt die Vorgabe nicht, weniger Takte nehmen.
        while (count > 1 && score.breakAt(_view, _measures[i + count - 2].lastIndex) != -1) {
          var w = header;
          for (var k = 0; k < count; k++) {
            w += _measureNatural(_measures[i + k], k == 0);
          }
          if (w <= avail * 1.02) break;
          count--;
        }
      } else {
        var w = header;
        count = 0;
        while (i + count < _measures.length) {
          final add = _measureNatural(_measures[i + count], count == 0);
          // Zusammengehaltene Takte bleiben in der Zeile, auch wenn es eng wird
          final keep = count > 0 && score.breakAt(_view, _measures[i + count - 1].lastIndex) == -1;
          if (count > 0 && w + add > avail && !keep) break;
          w += add;
          count++;
          if (score.breakAt(_view, _measures[i + count - 1].lastIndex) >= 1) break; // neue Zeile von Hand
        }
      }
      final s = _System(_measures.sublist(i, i + count))
        ..header = header
        ..first = first;
      systems.add(s);
      i += count;
    }
    // Breiten verteilen (Blocksatz)
    for (var k = 0; k < systems.length; k++) {
      final s = systems[k];
      s.x0 = options.marginLeft;
      s.x1 = options.marginLeft + avail;
      var fixed = s.header;
      var springs = 0.0;
      for (var j = 0; j < s.measures.length; j++) {
        final m = s.measures[j];
        final nat = _measureNatural(m, j == 0);
        final cs = m.colSum + _emptyW(m);
        fixed += nat - cs;
        springs += cs;
      }
      var factor = springs > 0 ? (avail - fixed) / springs : 1.0;
      final last = k == systems.length - 1;
      if (last && factor > 1.6 && (hint == null)) {
        factor = 1.3;
        // Letzte Zeile nicht über die ganze Breite ziehen.
      }
      if (factor < 0.5) factor = 0.5;
      var x = s.x0 + s.header;
      for (var j = 0; j < s.measures.length; j++) {
        final m = s.measures[j];
        m.x = j == 0 ? s.x0 : x;
        var cx = x + m.padL;
        if (j > 0) cx += _changeWidth(m);
        m.changeW = j > 0 ? _changeWidth(m) : 0;
        for (final c in m.cols) {
          c.x = cx + c.accW;
          cx += c.natural * factor;
        }
        cx += _emptyW(m) * factor;
        cx += m.padR;
        m.w = cx - m.x;
        x = cx;
      }
      if (last && factor != (springs > 0 ? (avail - fixed) / springs : 1.0)) s.x1 = x;
      // Rundungsfehler: letzte Taktlinie genau ans Zeilenende.
      final lastM = s.measures.last;
      lastM.w = s.x1 - lastM.x;
    }
    return systems;
  }

  // ───────────────────────── Seiten ─────────────────────────

  ScoreLayout _paginate(List<_System> systems) {
    final pages = <PageDisplay>[];
    var page = _newPage(options.pageWidth, options.pageHeight);
    pages.add(page);
    var y = options.marginTop;
    y = _drawHeader(page, y);
    y = _drawSetup(page, y);
    y = _drawDiagrams(page, y);
    var prevKey = const KeySignature(0);
    var firstOnPage = true;
    final placed = <_Placed>[];
    for (var si = 0; si < systems.length; si++) {
      final s = systems[si];
      final sb = _SystemBuilder(this, s, si, systems);
      final out = sb.build(prevKey);
      prevKey = _keyOf(s.measures.last.mb);
      final height = out.bottom - out.top;
      var top = firstOnPage ? y : y + options.systemGap;
      final pageBreak = si > 0 && score.breakAt(_view, systems[si - 1].measures.last.lastIndex) == 2;
      if ((top + height > options.pageHeight - options.marginBottom || pageBreak) && !firstOnPage) {
        page = _newPage(options.pageWidth, options.pageHeight);
        pages.add(page);
        top = options.marginTop;
      }
      placed.add(_Placed(page, page.items.length, page.handles.length, page.systems.length));
      top = _systemNudge(page, s, top, height);
      final dy = top - out.top;
      for (final it in out.items) {
        page.items.add(shift(it, 0, dy));
      }
      for (final h in sb.handles) {
        page.handles.add(h.shifted(0, dy));
      }
      page.systems.add(_box(s, sb, top, height, out.top));
      y = top + height;
      placed.last.bottom = y;
      firstOnPage = false;
    }
    if (score.pageSetup.fillPages) _fillPages(placed);
    // Copyright unten auf der ersten Seite, Seitenzahlen
    _drawCopyright(pages.first);
    _pageNumbers(pages);
    return ScoreLayout(pages, multiRests: List.of(_multiRests));
  }

  /// Seiten füllen: auf jeder Seite ausser der letzten rutschen die Zeilen auseinander, bis die
  /// unterste den unteren Rand erreicht (die erste bleibt stehen).
  void _fillPages(List<_Placed> placed) {
    final groups = <List<_Placed>>[];
    for (final p in placed) {
      if (groups.isEmpty || groups.last.first.page != p.page) {
        groups.add([p]);
      } else {
        groups.last.add(p);
      }
    }
    for (var g = 0; g < groups.length - 1; g++) {
      final list = groups[g];
      final page = list.first.page;
      final extra = options.pageHeight - options.marginBottom - list.last.bottom;
      if (list.length < 2 || extra <= 0.01) continue;
      for (var j = 1; j < list.length; j++) {
        final dy = extra * j / (list.length - 1);
        final a = list[j];
        final b = j + 1 < list.length ? list[j + 1] : null;
        for (var i = a.items; i < (b?.items ?? page.items.length); i++) {
          page.items[i] = shift(page.items[i], 0, dy);
        }
        for (var i = a.handles; i < (b?.handles ?? page.handles.length); i++) {
          page.handles[i] = page.handles[i].shifted(0, dy);
        }
        for (var i = a.boxes; i < (b?.boxes ?? page.systems.length); i++) {
          page.systems[i] = page.systems[i].shifted(dy);
        }
      }
    }
  }

  /// Lage einer gesetzten Zeile (für Markierung, Cursor und Antippen).
  SystemBox _box(_System s, _SystemBuilder sb, double top, double height, double outTop) => SystemBox(
    track: _inScore ? trackIndex : null,
    top: top,
    bottom: top + height,
    firstBar: s.measures.first.index,
    lastBar: s.measures.last.lastIndex,
    staffTop: _tabOnly ? null : top - outTop,
    topDiatonic: _topDiatonic(s.measures.first.bar.clef),
    tabTop: _tab ? sb._tabTop + top - outTop : null,
    tabSpacing: options.tabLineSpacing,
    strings: _tab ? _track.staff.stringCount : 0,
    bars: [
      for (var j = 0; j < s.measures.length; j++)
        if (s.measures[j].count > 1)
          // Mehrtaktpause: jeder Takt bekommt ein gleich breites Stück des Balkens
          ..._multiSpans(s.measures[j], j == 0 ? s.x0 + s.header : s.measures[j].x)
        else
          BarSpan(
            s.measures[j].index,
            j == 0 ? s.x0 + s.header : s.measures[j].x,
            s.measures[j].x + s.measures[j].w,
            s.measures[j].mb.length.toDouble(),
            [for (final c in s.measures[j].cols) (c.onset.toDouble(), c.x + 0.6)],
          ),
    ],
  );

  List<BarSpan> _multiSpans(_Meas m, double x0) {
    final w = (m.x + m.w - x0) / m.count;
    return [
      for (var k = 0; k < m.count; k++)
        BarSpan(m.index + k, x0 + k * w, x0 + (k + 1) * w, score.masterBars[m.index + k].length.toDouble(), const []),
    ];
  }

  /// Endlos-Ansicht: eine Zeile mit allen Takten, ohne Blocksatz.
  ScoreLayout _endlessLayout() {
    final s = _System(List.of(_measures))
      ..header = _headerWidth(_measures.first, true)
      ..first = true
      ..x0 = options.marginLeft;
    const factor = LayoutOptions.endlessSpacing;
    var x = s.x0 + s.header;
    for (var j = 0; j < s.measures.length; j++) {
      final m = s.measures[j];
      m.x = j == 0 ? s.x0 : x;
      m.changeW = j > 0 ? _changeWidth(m) : 0;
      var cx = x + m.padL + m.changeW;
      for (final c in m.cols) {
        c.x = cx + c.accW;
        cx += c.natural * factor;
      }
      cx += _emptyW(m) * factor;
      cx += m.padR;
      m.w = cx - m.x;
      x = cx;
    }
    s.x1 = x;
    final sb = _SystemBuilder(this, s, 0, [s]);
    final out = sb.build(const KeySignature(0));
    final height = out.bottom - out.top;
    const top = 4.0;
    final page = _newPage(s.x1 + options.marginRight, top + height + 4);
    final dy = top - out.top;
    for (final it in out.items) {
      page.items.add(shift(it, 0, dy));
    }
    for (final h in sb.handles) {
      page.handles.add(h.shifted(0, dy));
    }
    page.systems.add(_box(s, sb, top, height, out.top));
    return ScoreLayout([page]);
  }

  double _drawHeader(PageDisplay page, double y) {
    final info = score.info;
    final cx = options.pageWidth / 2;
    final de = options.germanNoteNames;
    final top = y;
    // Abstände wachsen mit der Schrift (Grösse geteilt durch die Grundgrösse)
    double r(String kind) => _st(kind).size / textKind(kind).size;
    final ts = r('title'), xs = _st('credits').size / 1.25;
    // Bei mehreren Spuren: Name des Instruments oben links (Einzelstimmen beim Drucken)
    final part = score.tracks.length > 1 && !_inScore ? _track.name.trim() : '';
    if (part.isNotEmpty) {
      _head(
        page,
        'part',
        de ? 'Instrument' : 'Instrument',
        _ti('part', part, options.marginLeft, y + 3.0, TextRole.credit),
        options.marginLeft,
        top,
      );
    }
    if (info.title.isNotEmpty) {
      y += 3.0 * ts;
      _head(
        page,
        'title',
        de ? 'Titel' : 'Title',
        _ti('title', info.title, cx, y, TextRole.title, align: TextAlign.center),
        cx,
        top,
      );
      y += 1.2 * ts;
    } else if (part.isNotEmpty) {
      y += 4.2 * r('part');
    }
    if (info.subtitle.isNotEmpty) {
      final ss = r('subtitle');
      y += 2.0 * ss;
      _head(
        page,
        'subtitle',
        de ? 'Untertitel' : 'Subtitle',
        _ti('subtitle', info.subtitle, cx, y, TextRole.subtitle, align: TextAlign.center),
        cx,
        top,
      );
      y += 0.6 * ss;
    }
    if (info.artist.isNotEmpty) {
      final as = r('artist');
      y += 1.8 * as;
      _head(
        page,
        'artist',
        de ? 'Interpret' : 'Artist',
        _ti('artist', info.artist, cx, y, TextRole.credit, align: TextAlign.center),
        cx,
        top,
      );
      y += 0.6 * as;
    }
    if (info.album.isNotEmpty) {
      final al = r('album');
      y += 1.6 * al;
      _head(page, 'album', 'Album', _ti('album', info.album, cx, y, TextRole.credit, align: TextAlign.center), cx, top);
      y += 0.5 * al;
    }
    // Rechts: Text und Musik; links: wer die Noten geschrieben hat
    final words = info.words.trim(), music = info.music.trim();
    final right = <String>[
      if (words.isNotEmpty && words == music)
        (de ? 'Text und Musik: ' : 'Words and music: ') + words
      else ...[
        if (words.isNotEmpty) (de ? 'Text: ' : 'Words: ') + words,
        if (music.isNotEmpty) (de ? 'Musik: ' : 'Music: ') + music,
      ],
    ];
    final left = <String>[
      if (info.tabber.trim().isNotEmpty) (de ? 'Transkription: ' : 'Transcribed by ') + info.tabber.trim(),
    ];
    // Unter dem Titel beginnen, damit sich nichts überdeckt
    var side = top + (info.title.isNotEmpty ? 2.0 + 4.4 * ts : 1.5);
    var ry = side, ly = side;
    for (final t in right) {
      ry += 1.6 * xs;
      _head(
        page,
        'credits',
        de ? 'Text und Musik' : 'Words and music',
        _ti('credits', t, options.pageWidth - options.marginRight, ry, TextRole.credit, align: TextAlign.right),
        options.pageWidth - options.marginRight,
        top,
      );
    }
    for (final t in left) {
      ly += 1.6 * r('tabber');
      _head(
        page,
        'tabber',
        de ? 'Transkription' : 'Transcriber',
        _ti('tabber', t, options.marginLeft, ly, TextRole.credit),
        options.marginLeft,
        top,
      );
    }
    y = math.max(y, math.max(ry, ly) + 0.4);
    // Anleitungen über der ersten Zeile
    for (final line in info.instructions.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      y += 1.9 * r('instructions');
      _head(
        page,
        'instructions',
        de ? 'Anleitungen' : 'Instructions',
        _ti('instructions', t, options.marginLeft, y, TextRole.text),
        options.marginLeft,
        top,
      );
    }
    return y + 2.5;
  }

  /// Text im Kopf bzw. Fuss der Seite: mit Verschiebung aus dem Stück und Anfasser (Anker [ax], [ay]).
  void _head(PageDisplay page, String key, String label, TextItem t, double ax, double ay) {
    final n = score.headNudge(_view, key);
    final hidden = score.hidden.contains(key);
    if (hidden && !options.showHidden) return;
    final it = t.moved(n.dx, n.dy, ghost: hidden);
    page.items.add(it);
    page.handles.add(_textHandle(LayoutRef(key), label, it, ax, ay, n));
  }

  /// Anfasser für einen Text.
  LayoutHandle _textHandle(LayoutRef ref, String label, TextItem it, double ax, double ay, Nudge n) {
    final w = measurer.width(it.text, it.role, it.size, bold: it.bold, italic: it.italic);
    final left = switch (it.align) {
      TextAlign.left => it.x,
      TextAlign.center => it.x - w / 2,
      TextAlign.right => it.x - w,
    };
    return handleFor(ref, label, left, it.y - it.size * 0.8, left + w, it.y + it.size * 0.25, ax, ay, n, refX: it.x);
  }

  /// Anfasser: der Bezugspunkt liegt auf der Seite des Umrisses, die zum Anker zeigt.
  static LayoutHandle handleFor(
    LayoutRef ref,
    String label,
    double left,
    double top,
    double right,
    double bottom,
    double ax,
    double ay,
    Nudge n, {
    double? refX,
  }) => LayoutHandle(
    ref: ref,
    label: label,
    left: left,
    top: top,
    right: right,
    bottom: bottom,
    anchorX: ax,
    anchorY: ay,
    refX: refX ?? left,
    refY: bottom <= ay ? bottom : top,
    dx: n.dx,
    dy: n.dy,
  );

  /// Zeile von Hand verschoben (nur senkrecht): neue Oberkante; dazu der Anfasser am linken Rand.
  double _systemNudge(PageDisplay page, _System s, double top, double height, {double? x0}) {
    final first = s.measures.first.index;
    final n = score.barNudge(_view, first, 'system');
    final left = (x0 ?? s.x0) - 3.0;
    page.handles.add(
      handleFor(
        LayoutRef('system', bar: first),
        '${options.germanNoteNames ? 'Zeile ab Takt' : 'Line from bar'} ${first + 1}',
        left,
        top + n.dy,
        left + 2.0,
        top + n.dy + height,
        left + 1.0,
        top,
        n,
        refX: left + 1.0,
      ),
    );
    return top + n.dy;
  }

  /// Seitenzahlen „1 / 3“ (ab zwei Seiten): rechts, in der Mitte, aussen (abwechselnd) oder keine.
  void _pageNumbers(List<PageDisplay> pages) {
    final mode = options.pageNumbers;
    if (pages.length < 2 || mode == 3) return;
    for (var p = 0; p < pages.length; p++) {
      final left = mode == 2 && p.isOdd;
      pages[p].items.add(
        _ti(
          'pageNumber',
          '${p + 1} / ${pages.length}',
          mode == 1 ? options.pageWidth / 2 : (left ? options.marginLeft : options.pageWidth - options.marginRight),
          options.pageHeight - options.marginBottom / 2,
          TextRole.small,
          align: mode == 1 ? TextAlign.center : (left ? TextAlign.left : TextAlign.right),
        ),
      );
    }
  }

  /// Taktnummer zeigen? Am Zeilenanfang [lineStart] bzw. mitten in der Zeile.
  bool _showBarNumber(int index, {required bool lineStart}) {
    final n = score.barNumber(index);
    return switch (options.barNumbers) {
      0 => lineStart && n > 1,
      1 => n > 0 && n % 5 == 0,
      2 => n > 1,
      _ => false,
    };
  }

  /// Copyright unten auf der ersten Seite (verschiebbar).
  void _drawCopyright(PageDisplay page) {
    final cr = score.info.copyrightLine;
    if (cr.isEmpty) return;
    final bottom = options.pageHeight - options.marginBottom;
    _head(
      page,
      'copyright',
      'Copyright',
      _ti(
        'copyright',
        cr,
        options.pageWidth / 2,
        bottom + options.marginBottom / 2,
        TextRole.small,
        align: TextAlign.center,
      ),
      options.pageWidth / 2,
      bottom,
    );
  }

  // ───────────────────────── Kapo, Stimmung, Griffbilder ─────────────────────────

  /// TAB-Zeichen: Name und Grösse (auf die Höhe der Tabulatur gestreckt).
  String get _tabClef => _track.staff.stringCount == 4 ? '4stringTabClef' : '6stringTabClef';
  double get _tabClefScale =>
      ((_track.staff.stringCount - 1) * options.tabLineSpacing * 0.82) / Glyphs.get(_tabClef).height;
  double get _tabClefWidth => Glyphs.get(_tabClef).right * _tabClefScale;

  /// Übliche Stimmungen (tiefste Saite zuerst): dafür braucht es keine Saitennamen.
  static const _standardTunings = [
    [40, 45, 50, 55, 59, 64], // Gitarre
    [35, 40, 45, 50, 55, 59, 64], // 7-saitig
    [30, 35, 40, 45, 50, 55, 59, 64], // 8-saitig
    [28, 33, 38, 43], // Bass
    [23, 28, 33, 38, 43], // 5-saitiger Bass
    [28, 33, 38, 43, 48], // 5-saitiger Bass mit hoher C-Saite
    [23, 28, 33, 38, 43, 48], // 6-saitiger Bass
    [67, 60, 64, 69], // Ukulele
  ];

  bool get _standardTuning {
    final t = _track.staff.tuning;
    return _standardTunings.any(
      (s) => s.length == t.length && List.generate(s.length, (i) => s[i] == t[i]).every((b) => b),
    );
  }

  /// Stimmung mit ♭ schreiben (z. B. E♭ A♭ D♭ G♭ B♭ E♭), sonst mit ♯.
  late final bool _flatTuning = _track.staff.tuning.any((m) => const {3, 8, 10}.contains(m % 12));

  /// Name einer Saite (Tonklasse ohne Oktave).
  String _noteName(int midi) {
    final pc = midi % 12;
    final names = _flatTuning
        ? ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'G♭', 'G', 'A♭', 'A', 'B♭', 'B']
        : ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B'];
    var n = names[pc];
    if (options.germanNoteNames) {
      if (n == 'B') n = 'H';
      if (n == 'B♭') n = 'B';
    }
    return n;
  }

  /// Kapo und (ohne Tabulatur) eine besondere Stimmung über der ersten Zeile.
  double _drawSetup(PageDisplay page, double y) {
    final staff = _track.staff;
    if (!staff.isStringed) return y;
    final parts = <String>[];
    if (staff.capo > 0) parts.add('Capo ${staff.capo}');
    if (!_tab && !_standardTuning) parts.add(staff.tuning.map(_noteName).join(' '));
    if (parts.isEmpty) return y;
    y += 1.4;
    page.items.add(_ti('setup', parts.join('   ·   '), options.marginLeft, y, TextRole.text));
    return y + 1.6;
  }

  /// Griffbild für einen Akkord: aus der Datei, sonst aus der eingebauten Sammlung.
  ChordDiagram? _diagramFor(ChordDef def) {
    final staff = _track.staff;
    final d = def.diagram;
    if (d != null && d.stringCount == staff.stringCount) {
      if (!d.visible) return null;
      if (d.played >= 3 || d.edited) return d;
    }
    // Die Sammlung gilt für Griffe ohne Kapo.
    if (staff.capo != 0) return null;
    return ChordLibrary.lookup(def.name, staff.tuning);
  }

  double _drawDiagrams(PageDisplay page, double y) {
    if (!options.showChordDiagrams || !score.chordStyle.diagrams || !_track.staff.isStringed || _track.chords.isEmpty) {
      return y;
    }
    // Ausgeblendet: beim Drucken ganz weg (ohne Platz), am Bildschirm grau
    final hidden = score.hidden.contains('diagrams');
    if (hidden && !options.showHidden) return y;
    // Akkorde in der Reihenfolge ihres ersten Auftretens
    final names = <String>{};
    final list = <(String, ChordDiagram, String)>[];
    for (final bar in _track.bars) {
      for (final v in bar.voices) {
        for (final b in v.beats) {
          final id = b.chordId;
          if (id == null) continue;
          final def = _track.chords[id];
          if (def == null || def.name.trim().isEmpty || names.contains(def.name)) continue;
          names.add(def.name);
          final d = _diagramFor(def);
          if (d != null) list.add((_chordName(id), d, def.name));
        }
      }
    }
    if (list.isEmpty) return y;
    // Grösse nach „Seite einrichten“ (Griffbilder oben)
    final k = score.pageSetup.scaleOf('diagrams');
    final nameSize = _st('diagramName').size;
    final fs = 1.0 * k; // Bundabstand
    final gap = 1.6 * k;
    final n = _track.staff.stringCount;
    final ss = (n <= 6 ? 0.8 : 0.65) * k; // Saitenabstand
    const frets = 5;
    final gridW = (n - 1) * ss;
    var cw = gridW + 2.6 * k;
    for (final (name, _, _) in list) {
      cw = math.max(cw, _tw('diagramName', name, TextRole.chord) + 0.6);
    }
    final perRow = math.max(1, ((options.contentWidth + gap) / (cw + gap)).floor());
    final rowH = (2.6 + frets + 1.8) * k;
    y += 0.8;
    final y0 = y;
    final block = PageDisplay(0, 0);
    final spots = <(String, double, double, double, double)>[];
    var left = double.infinity, right = -double.infinity;
    for (var r = 0; r * perRow < list.length; r++) {
      final row = list.skip(r * perRow).take(perRow).toList();
      final total = row.length * cw + (row.length - 1) * gap;
      var x = options.marginLeft + (options.contentWidth - total) / 2;
      left = math.min(left, x);
      right = math.max(right, x + total);
      for (final (name, d, raw) in row) {
        _diagram(block, name, d, x + (cw - gridW) / 2, y, nameSize, ss, fs, frets, k: k);
        spots.add((raw, x, y, x + cw, y + rowH - 1.0 * k));
        x += cw + gap;
      }
      y += rowH;
    }
    // Das ganze Feld lässt sich im Layout verschieben (die Noten darunter bleiben, wo sie sind)
    final nd = score.headNudge(_view, 'diagrams');
    for (final it in block.items) {
      page.items.add(nd.isZero && !hidden ? it : shift(it, nd.dx, nd.dy, ghost: hidden));
    }
    page.handles.add(
      handleFor(
        LayoutRef('diagrams'),
        options.germanNoteNames ? 'Griffbilder' : 'Chord diagrams',
        left + nd.dx,
        y0 - 1.6 + nd.dy,
        right + nd.dx,
        y - 1.4 + nd.dy,
        options.marginLeft + options.contentWidth / 2,
        y0 - 0.8,
        nd,
        refX: (left + right) / 2 + nd.dx,
      ),
    );
    // Doppelklick auf ein Griffbild: bearbeiten
    for (final (name, l, t, r, b) in spots) {
      page.handles.add(
        handleFor(LayoutRef('diagram', track: trackIndex), name, l + nd.dx, t + nd.dy, r + nd.dx, b + nd.dy, l, t, nd),
      );
    }
    return y + 0.4;
  }

  /// Ein Griffbild: Name, darunter leere (o) und nicht gespielte (×) Saiten, Gitter mit Punkten.
  void _diagram(
    PageDisplay page,
    String name,
    ChordDiagram d,
    double gx,
    double y,
    double nameSize,
    double ss,
    double fs,
    int frets, {
    double k = 1,
  }) {
    final items = page.items;
    final n = d.stringCount;
    final gridW = (n - 1) * ss;
    if (name.isNotEmpty) {
      items.add(_ti('diagramName', name, gx + gridW / 2, y + 1.1 * k, TextRole.chord, align: TextAlign.center));
    }
    final gy = y + (name.isEmpty ? 1.1 : 2.6) * k;
    final lw = 0.09 * k, half = 0.045 * k;
    final pressed = d.frets.where((f) => f > 0);
    final maxF = pressed.isEmpty ? 0 : pressed.reduce(math.max);
    final minF = pressed.isEmpty ? 1 : pressed.reduce(math.min);
    final start = d.edited && d.baseFret >= 1 ? d.baseFret : (maxF <= frets ? 1 : minF);
    // Gitter
    for (var i = 0; i < n; i++) {
      items.add(LineItem(gx + i * ss, gy, gx + i * ss, gy + frets * fs, lw));
    }
    for (var r = 0; r <= frets; r++) {
      items.add(LineItem(gx - half, gy + r * fs, gx + gridW + half, gy + r * fs, lw));
    }
    if (start == 1) {
      items.add(LineItem(gx - half, gy - 0.15 * k, gx + gridW + half, gy - 0.15 * k, 0.3 * k));
    } else {
      items.add(TextItem('${start}fr', gx + gridW + 0.4 * k, gy + fs * 0.5 + 0.35 * k, TextRole.small, 0.95 * k));
    }
    // Barrés
    final barreAt = <int>{};
    for (final b in d.barres) {
      final row = b.fret - start;
      if (row < 0 || row >= frets) continue;
      final cy = gy + (row + 0.5) * fs;
      items.add(LineItem(gx + b.from * ss, cy, gx + b.to * ss, cy, 0.6 * k, roundCap: true));
      for (var i = b.from; i <= b.to; i++) {
        if (d.frets[i] == b.fret) barreAt.add(i);
      }
    }
    // Punkte und Markierungen über dem Sattel
    for (var i = 0; i < n && i < d.frets.length; i++) {
      final f = d.frets[i];
      final cx = gx + i * ss;
      final my = gy - 0.75 * k;
      if (f < 0) {
        final r = 0.22 * k;
        items.add(LineItem(cx - r, my - r, cx + r, my + r, 0.1 * k));
        items.add(LineItem(cx - r, my + r, cx + r, my - r, 0.1 * k));
      } else if (f == 0) {
        items.add(PathItem(ring(cx, my, 0.24 * k, 0.1 * k)));
      } else if (!barreAt.contains(i)) {
        final row = f - start;
        if (row >= 0 && row < frets) items.add(PathItem(circle(cx, gy + (row + 0.5) * fs, 0.3 * k)));
      }
    }
  }

  // ───────────────────────── Hilfen ─────────────────────────

  /// Akkordsymbol in Teilen (Grundton, Zusätze evtl. hochgestellt), nach den Einstellungen des Stücks.
  List<ChordPart> _chordParts(int id) {
    var name = _track.chords[id]?.name ?? '';
    if (name.trim().isEmpty) return const [];
    if (_viewShift != 0) {
      name = ScoreEditor.transposeChordName(name, _viewShift, score.masterBars.first.key.transposed(_viewShift).fifths);
    }
    return ChordSymbol.format(name, score.chordStyle, germanNames: options.germanNoteNames);
  }

  String _chordName(int id) =>
      _chordParts(id).map((p) => p.stack == null ? p.text : '(${p.stack!.reversed.join(',')})').join();

  /// Breite eines Akkordsymbols, wie es gezeichnet wird.
  double _chordWidth(List<ChordPart> parts, [TextLook? own]) {
    final st = _st('chord', own: own);
    return drawChord(parts, 0, 0, st.size, measurer, bold: st.bold, italic: st.italic).width;
  }

  /// Griffbilder über den Noten (statt bzw. zusätzlich zum Namen)?
  bool get _inlineDiagrams {
    final st = score.chordStyle;
    return st.show != 0 && (!st.diagramsStringedOnly || _track.staff.isStringed);
  }

  /// Masse der kleinen Griffbilder über den Noten: Saiten- und Bundabstand, Bünde, Höhe.
  /// Grösse nach „Seite einrichten“ (Griffbilder über den Noten).
  late final double _inlineK = score.pageSetup.scaleOf('inlineDiagrams');
  static const _inlineFrets = 4;
  double get _inlineSs => 0.55 * _inlineK;
  double get _inlineFs => 0.62 * _inlineK;
  double get _inlineH => (1.1 + _inlineFrets * 0.62 + 0.35) * _inlineK;

  String _fretText(Note n, bool parens) {
    var t = n.dead ? 'x' : '${n.fret}';
    // Flageolett: Bund in spitzen Klammern
    if (n.harmonic && n.harmonicType == 0 && !n.dead) t = '<$t>';
    return (parens || n.ghost) ? '($t)' : t;
  }
}

/// Baut eine Zeile (System) in eigenen Koordinaten: oberste Notenlinie bei y = 0.
class _SystemBuilder {
  _SystemBuilder(this.e, this.s, this.index, this.all);
  final Engraver e;
  final _System s;
  final int index;
  final List<_System> all;

  final items = <DisplayItem>[];
  double top = 0;
  double bottom = 4;

  /// Anfasser für das Layout (Lage in der Zeile; beim Setzen auf die Seite verschoben).
  final handles = <LayoutHandle>[];

  bool get _de => e.options.germanNoteNames;

  /// Verweis auf einen Schlag (für Verschiebungen).
  LayoutRef _beatRef(_Ev ev, String key) => LayoutRef(
    key,
    track: e.trackIndex,
    bar: ev.bar,
    voice: ev.voice,
    beat: track.bars[ev.bar].voices[ev.voice].beats.indexOf(ev.beat),
  );

  /// Oberste bzw. unterste Linie (Noten, sonst Tabulatur): daran hängen Akkorde, Texte, Dynamik.
  double get _lineTop => e._tabOnly ? _tabTop : 0.0;
  double get _lineBottom => e._tabOnly ? _tabBottom : 4.0;

  Track get track => e._track;
  int get firstBar => s.measures.first.index;
  int get lastBar => s.measures.last.index;
  bool inSystem(_Ev ev) => ev.bar >= firstBar && ev.bar <= lastBar;

  /// Verschiebung des Elements, das gerade gezeichnet wird: Sie zählt nicht für die Höhe der
  /// Zeile, damit ein verschobenes Element nichts anderes verschiebt.
  Nudge _nudge = Nudge.zero;

  /// Was seit [start] gezeichnet wurde, um [n] verschieben (die Höhe der Zeile bleibt, wie sie ohne
  /// Verschiebung wäre) und einen Anfasser dafür anlegen.
  void _nudged(int start, LayoutRef ref, String label, Nudge n, double ax, double ay) {
    if (start >= items.length) return;
    var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
    for (var i = start; i < items.length; i++) {
      if (!n.isZero) items[i] = shift(items[i], n.dx, n.dy);
      final (x0, x1) = _xBounds(items[i]);
      final (y0, y1) = _bounds(items[i]);
      l = math.min(l, x0);
      r = math.max(r, x1);
      t = math.min(t, y0);
      b = math.max(b, y1);
    }
    if (!l.isFinite || !t.isFinite) return;
    handles.add(Engraver.handleFor(ref, label, l, t, math.max(r, l + 0.6), math.max(b, t + 0.6), ax, ay, n));
  }

  (double, double) _xBounds(DisplayItem it) {
    switch (it) {
      case GlyphItem g:
        final d = Glyphs.get(g.name);
        return (g.x + d.left * g.scale, g.x + d.right * g.scale);
      case LineItem l:
        return (math.min(l.x1, l.x2), math.max(l.x1, l.x2));
      case RectItem r:
        return (r.x, r.x + r.width);
      case TextItem t:
        final w = tw(t.text, t.role, t.size, bold: t.bold, italic: t.italic);
        final x0 = t.align == TextAlign.center ? t.x - w / 2 : (t.align == TextAlign.right ? t.x - w : t.x);
        return (x0, x0 + w);
      case PathItem p:
        var mn = double.infinity, mx = -double.infinity;
        final c = p.commands;
        var i = 0;
        while (i < c.length) {
          final op = c[i].toInt();
          final k = (op == 0 || op == 1) ? 1 : (op == 3 ? 3 : 0);
          for (var j = 0; j < k; j++) {
            final x = c[i + 1 + j * 2];
            mn = math.min(mn, x);
            mx = math.max(mx, x);
          }
          i += 1 + k * 2;
        }
        return (mn, mx);
    }
  }

  /// Was gerade gezeichnet wird, ist ausgeblendet: am Bildschirm grau, sonst gar nicht; es nimmt
  /// keinen Platz in der Höhe der Zeile.
  bool _ghost = false;

  /// [draw] als ausgeblendet zeichnen, wenn [hidden].
  void _hidden(bool hidden, void Function() draw) {
    if (!hidden) return draw();
    final was = _ghost;
    _ghost = true;
    draw();
    _ghost = was;
  }

  void add(DisplayItem it) {
    if (_ghost) {
      if (e.options.showHidden) items.add(shift(it, 0, 0, ghost: true));
      return;
    }
    items.add(it);
    final (t, b) = _bounds(_nudge.isZero ? it : shift(it, -_nudge.dx, -_nudge.dy));
    top = math.min(top, t);
    bottom = math.max(bottom, b);
  }

  (double, double) _bounds(DisplayItem it) {
    switch (it) {
      case GlyphItem g:
        final d = Glyphs.get(g.name);
        return (g.y - d.top * g.scale, g.y - d.bottom * g.scale);
      case LineItem l:
        return (math.min(l.y1, l.y2) - l.thickness / 2, math.max(l.y1, l.y2) + l.thickness / 2);
      case RectItem r:
        return (r.y, r.y + r.height);
      case TextItem t:
        return (t.y - t.size * 0.8, t.y + t.size * 0.25);
      case PathItem p:
        var mn = double.infinity, mx = -double.infinity;
        final c = p.commands;
        var i = 0;
        while (i < c.length) {
          final op = c[i].toInt();
          final n = (op == 0 || op == 1) ? 1 : (op == 3 ? 3 : 0);
          for (var k = 0; k < n; k++) {
            final y = c[i + 2 + k * 2];
            mn = math.min(mn, y);
            mx = math.max(mx, y);
          }
          i += 1 + n * 2;
        }
        return (mn.isFinite ? mn : 0, mx.isFinite ? mx : 0);
    }
  }

  void glyph(String name, double x, double y, {double scale = 1}) =>
      add(GlyphItem(Glyphs.named(name), x, y, scale: scale));
  void line(double x1, double y1, double x2, double y2, double t, {(double, double)? dash}) =>
      add(LineItem(x1, y1, x2, y2, t, dash: dash));
  void text(
    String t,
    double x,
    double y,
    TextRole role,
    double size, {
    TextAlign align = TextAlign.left,
    bool bold = false,
    bool italic = false,
  }) => add(TextItem(t, x, y, role, size, align: align, bold: bold, italic: italic));
  double tw(String t, TextRole role, double size, {bool bold = false, bool italic = false}) =>
      e.measurer.width(t, role, size, bold: bold, italic: italic);

  /// Text im Aussehen der Textart [kind] (Seite einrichten → Texte); gibt die Breite zurück.
  double styled(
    String kind,
    String t,
    double x,
    double y,
    TextRole role, {
    TextAlign align = TextAlign.left,
    TextLook? own,
    double? size,
    bool? bold,
    bool? italic,
  }) {
    final it = e._ti(kind, t, x, y, role, align: align, own: own, size: size, bold: bold, italic: italic);
    add(it);
    return e.measurer.width(t, role, it.size, bold: it.bold, italic: it.italic);
  }

  Iterable<_Ev> get events sync* {
    for (final m in s.measures) {
      for (final c in m.cols) {
        yield* c.evs;
      }
    }
  }

  ({List<DisplayItem> items, double top, double bottom}) build(KeySignature prevKey) {
    if (e._tabOnly) return _buildTabOnly();
    _staff();
    _header();
    for (var j = 0; j < s.measures.length; j++) {
      _measure(s.measures[j], j);
    }
    _stemsAndBeams();
    for (final ev in events) {
      _notes(ev);
    }
    _ties();
    _slurs();
    _legatoAndSlides();
    _tuplets();
    final notesTop = top;
    final notesBottom = bottom;
    _above(notesTop);
    _below(notesBottom);
    if (e._tab) _tabStaff();
    // Linie links über alle Notensysteme der Zeile
    if (e._tab) line(s.x0, 0 - _staffLineT / 2, s.x0, _tabBottom + _staffLineT / 2, _thinT);
    return (items: items, top: top, bottom: bottom);
  }

  /// Zeile nur mit Tabulatur: Rhythmus darunter, Akkorde und Formteile darüber.
  ({List<DisplayItem> items, double top, double bottom}) _buildTabOnly() {
    _tabStaff();
    final m0 = s.measures.first;
    final x = s.x0 + 0.8 + math.max(2.7, e._tabClefWidth) + 0.9;
    final mid = (_tabTop + _tabBottom) / 2;
    if (s.first || m0.timeChange) _timeSig(m0.mb.time, x, center: mid);
    for (var j = 1; j < s.measures.length; j++) {
      final m = s.measures[j];
      if (m.timeChange) _timeSig(m.mb.time, m.x + 0.3, center: mid);
    }
    if (e._topStaff && e._showBarNumber(m0.index, lineStart: true)) {
      styled('barNumber', '${e.score.barNumber(m0.index)}', s.x0, _tabTop - 1.0, TextRole.barNumber);
    }
    for (var j = 1; j < s.measures.length; j++) {
      final m = s.measures[j];
      if (e._topStaff && e._showBarNumber(m.index, lineStart: false)) {
        styled('barNumber', '${e.score.barNumber(m.index)}', m.x + 0.2, _tabTop - 1.0, TextRole.barNumber);
      }
    }
    final rhythmBottom = _tabRhythm();
    // Anschlag und Fermate über der Tabulatur
    final aboveY = top - 0.6;
    for (final ev in events) {
      if (ev.voice != 0) continue;
      var y = aboveY;
      final cx = ev.x + ev.headW / 2;
      if (ev.beat.pickStroke != 0) {
        final name = ev.beat.pickStroke > 0 ? 'stringsDownBow' : 'stringsUpBow';
        final g = Glyphs.get(name);
        glyph(name, cx - g.right / 2, y);
        y -= g.height + 0.4;
      }
      if (ev.beat.fermata) {
        final g = Glyphs.get('fermataAbove');
        glyph('fermataAbove', cx - g.right / 2, y);
        y -= g.height + 0.3;
      }
      _fingerings(ev, cx, y);
    }
    _above(top);
    _below(rhythmBottom);
    return (items: items, top: top, bottom: bottom);
  }

  /// Rhythmus unter der Tabulatur (Hauptstimme): Hälse nach unten, waagrechte Balken.
  /// Gibt die Unterkante zurück.
  double _tabRhythm() {
    final y0 = _tabBottom + 1.0;
    final yEnd = _tabBottom + 3.6;
    final restY = (y0 + yEnd) / 2;
    // Pausen stehen in der Mitte der Tabulatur; ganze und halbe Pausen hängen bzw. liegen
    // an der Linie über bzw. unter der Mitte
    final sp = e.options.tabLineSpacing;
    final tabMid = (_tabTop + _tabBottom) / 2;
    final lineAbove = _tabTop + ((tabMid - _tabTop) / sp - 0.01).floor() * sp;
    final lineBelow = _tabTop + ((tabMid - _tabTop) / sp + 0.01).ceil() * sp;
    double stemX(_Ev ev) => ev.x + ev.headW / 2;
    for (final ev in events) {
      if (ev.voice != 0) continue;
      final v = ev.value;
      if (ev.isRest) {
        _hidden(ev.beat.hidden.contains('rest'), () => _tabRest(ev, lineAbove, lineBelow, tabMid));
        continue;
      }
      if (v.log2 < 1) {
        // Ganze: kein Hals, dafür ein kleiner offener Notenkopf (sonst sähe man die Länge nicht)
        final name = v == NoteValue.doubleWhole ? 'noteheadDoubleWhole' : 'noteheadWhole';
        const k = 0.75;
        final g = Glyphs.get(name);
        final cy = (y0 + yEnd) / 2;
        final gx = stemX(ev) - (g.left + g.right) / 2 * k;
        glyph(name, gx, cy, scale: k);
        for (var d = 0; d < ev.beat.duration.dots; d++) {
          glyph('augmentationDot', gx + g.right * k + 0.3 + d * 0.5, cy);
        }
        ev.stemTip = y0;
        continue;
      }
      final x = stemX(ev);
      // Halbe: kurzer Hals
      final from = v == NoteValue.half ? restY : y0;
      line(x, from, x, yEnd, _stemT);
      ev.stemBase = from;
      ev.stemTip = yEnd;
      if (ev.beam == null && v.hasFlag) {
        final name = switch (v.flagCount) {
          1 => 'flag8thDown',
          2 => 'flag16thDown',
          3 => 'flag32ndDown',
          4 => 'flag64thDown',
          _ => 'flag128thDown',
        };
        final a = Glyphs.get(name).anchors['stemDownSW'] ?? const Pt(0, 0);
        glyph(name, x - _stemT / 2 - a.x, yEnd + a.y);
      }
      for (var d = 0; d < ev.beat.duration.dots; d++) {
        glyph('augmentationDot', x + 0.45 + d * 0.5, (from + yEnd) / 2 - 0.2);
      }
      // Tremolo-Picking: Striche am Hals
      final n = ev.beat.tremolo;
      for (var k = 0; k < n; k++) {
        final yy = (from + yEnd) / 2 + (k - (n - 1) / 2) * 0.7;
        add(PathItem([0, x - 0.5, yy + 0.2, 1, x + 0.5, yy - 0.15, 1, x + 0.5, yy - 0.4, 1, x - 0.5, yy - 0.05, 4]));
      }
    }
    // Balken, waagrecht am Halsende
    for (final m in s.measures) {
      for (final g in m.beams) {
        final evs = g.evs.where((ev) => ev.voice == 0 && !ev.isRest).toList();
        if (evs.length < 2) continue;
        final maxFlags = evs.map((ev) => ev.value.flagCount).reduce(math.max);
        add(beam(stemX(evs.first) - _stemT / 2, yEnd, stemX(evs.last) + _stemT / 2, yEnd, _beamT, down: false));
        for (var level = 2; level <= maxFlags; level++) {
          final y = yEnd - (level - 1) * (_beamT + _beamGap);
          var k = 0;
          while (k < evs.length) {
            if (evs[k].value.flagCount < level) {
              k++;
              continue;
            }
            var j = k;
            while (j + 1 < evs.length && evs[j + 1].value.flagCount >= level) {
              j++;
            }
            double xa, xb;
            if (j > k) {
              xa = stemX(evs[k]) - _stemT / 2;
              xb = stemX(evs[j]) + _stemT / 2;
            } else {
              final ev = evs[k];
              final toLeft =
                  k == evs.length - 1 || (k > 0 && ev.beat.duration.dots == 0 && evs[k - 1].beat.duration.dots > 0);
              xa = toLeft ? stemX(ev) + _stemT / 2 - 1.1 : stemX(ev) - _stemT / 2;
              xb = xa + 1.1;
            }
            add(beam(xa, y, xb, y, _beamT, down: false));
            k = j + 1;
          }
        }
      }
    }
    _tuplets(belowY: yEnd + 0.2);
    return yEnd + 0.5;
  }

  /// Pause in der Tab-Ansicht (ganze an der Linie über der Mitte, halbe auf der darunter).
  void _tabRest(_Ev ev, double lineAbove, double lineBelow, double tabMid) {
    final v = ev.value;
    if (ev.fullBarRest) {
      final m = s.measures.firstWhere((m) => m.index == ev.bar);
      final start = m == s.measures.first ? _contentStart : m.x;
      final mid = (start + m.x + m.w) / 2;
      glyph('restWhole', mid - Glyphs.get('restWhole').right / 2, lineAbove);
      return;
    }
    final name = switch (v) {
      NoteValue.doubleWhole => 'restDoubleWhole',
      NoteValue.whole => 'restWhole',
      NoteValue.half => 'restHalf',
      NoteValue.quarter => 'restQuarter',
      NoteValue.eighth => 'rest8th',
      NoteValue.sixteenth => 'rest16th',
      NoteValue.thirtySecond => 'rest32nd',
      NoteValue.sixtyFourth => 'rest64th',
      NoteValue.hundredTwentyEighth => 'rest128th',
    };
    final g = Glyphs.get(name);
    final y = switch (v) {
      NoteValue.whole || NoteValue.doubleWhole => lineAbove,
      NoteValue.half => lineBelow,
      _ => tabMid,
    };
    glyph(name, ev.x + ev.headW / 2 - g.right / 2, y);
    for (var d = 0; d < ev.beat.duration.dots; d++) {
      glyph('augmentationDot', ev.x + ev.headW / 2 + g.right / 2 + 0.3 + d * 0.5, tabMid - 0.5);
    }
  }

  // ── Notensystem ──

  void _staff() {
    for (var k = 0; k < 5; k++) {
      line(s.x0, k.toDouble(), s.x1, k.toDouble(), _staffLineT);
    }
  }

  double _keyYOffset(Clef c) => switch (c) {
    Clef.bass => 1.0,
    Clef.alto => 0.5,
    Clef.tenor => -0.5,
    _ => 0.0,
  };

  /// Tonart zeichnen ab x; gibt die Breite zurück.
  double _keySig(KeySignature k, double x, Clef clef) {
    if (clef == Clef.neutral) return 0; // Schlagzeug: keine Tonart
    const sharpY = [0.0, 1.5, -0.5, 1.0, 2.5, 0.5, 2.0];
    const flatY = [2.0, 0.5, 2.5, 1.0, 3.5, 1.5, 4.0];
    final off = _keyYOffset(clef);
    final n = k.fifths.abs().clamp(0, 7);
    for (var i = 0; i < n; i++) {
      if (k.fifths > 0) {
        glyph('accidentalSharp', x + i * 1.0, sharpY[i] + off);
      } else {
        glyph('accidentalFlat', x + i * 1.0, flatY[i] + off);
      }
    }
    return n * 1.0;
  }

  void _timeSig(TimeSignature t, double x, {double center = 2}) {
    void number(String digits, double y) {
      final w = digits.length * 1.8;
      var cx = x + (math.max(t.beats.toString().length, t.beatType.toString().length) * 1.8 - w) / 2;
      for (final ch in digits.split('')) {
        glyph('timeSig$ch', cx, y);
        cx += 1.8;
      }
    }

    number('${t.beats}', center - 1);
    number('${t.beatType}', center + 1);
  }

  String _clefGlyph(Clef c) => switch (c) {
    Clef.treble8vb when e._viewShift != 0 => 'gClef',
    Clef.treble8vb => 'gClef8vb',
    Clef.bass => 'fClef',
    Clef.alto || Clef.tenor => 'cClef',
    Clef.neutral => 'unpitchedPercussionClef1',
    _ => 'gClef',
  };

  double _clefY(Clef c) => switch (c) {
    Clef.bass => 1,
    Clef.alto => 2,
    Clef.tenor => 1,
    Clef.neutral => 2,
    _ => 3,
  };

  void _header() {
    final m = s.measures.first;
    final clef = m.bar.clef;
    var x = s.x0 + 0.8;
    glyph(_clefGlyph(clef), x, _clefY(clef));
    x += 2.7 + 0.9;
    final kw = _keySig(e._keyOf(m.mb), x, clef);
    x += kw + (kw > 0 ? 0.6 : 0);
    if (s.first || m.timeChange) _timeSig(m.mb.time, x);
    // Taktnummer über dem Schlüssel (ausser beim ersten Takt)
    if (e._topStaff && e._showBarNumber(m.index, lineStart: true)) {
      styled('barNumber', '${e.score.barNumber(m.index)}', s.x0, -2.2, TextRole.barNumber);
    }
  }

  // ── Takt: Taktlinien, Wiederholungen, Wechsel ──

  double get _contentStart => s.x0 + s.header;

  void _measure(_Meas m, int j) {
    // Taktnummer mitten in der Zeile (alle 5 bzw. jeder Takt)
    if (j > 0 && e._topStaff && e._showBarNumber(m.index, lineStart: false)) {
      styled('barNumber', '${e.score.barNumber(m.index)}', m.x + 0.2, -2.2, TextRole.barNumber);
    }
    final startX = j == 0 ? _contentStart : m.x;
    var x = startX;
    if (j > 0) {
      if (m.clefChange) {
        // Kleiner Schlüssel gleich nach dem Taktstrich
        glyph(_clefGlyph(m.bar.clef), x + 0.5, _clefY(m.bar.clef), scale: 0.75);
        x += Engraver._clefChangeWidth;
      }
      if (m.keyChange) {
        x += 0.4;
        x += _keySig(e._keyOf(m.mb), x, m.bar.clef) + 0.4;
      }
      if (m.timeChange) {
        _timeSig(m.mb.time, x + 0.3);
      }
    }
    if (m.mb.repeatStart) {
      final rx = j == 0 ? _contentStart - 0.2 : m.x;
      _repeatStart(rx, 0, 4);
    }
    // Taktlinie am Ende
    final end = m.x + m.w;
    final isLast = m.lastIndex == e.score.masterBars.length - 1;
    _barline(end, 0, 4, m, isLast);
    if (m.simile != 0) {
      _simileMark(m, j, 2.0);
    } else if (m.count > 1) {
      _multiRest((j == 0 ? _contentStart : m.x + m.changeW) + 1, end - 1, 2.0, -1.6, m.count);
    } else if (m.empty || (m.voices.isNotEmpty && m.voices.every((v) => v.isEmpty))) {
      final mid = ((j == 0 ? _contentStart : m.x) + end) / 2;
      glyph('restWhole', mid - Glyphs.get('restWhole').right / 2, 1);
    }
  }

  /// Mehrtaktpause: dicker Balken auf der Mittellinie [cy] mit Endstrichen, darüber die Zahl der Takte.
  void _multiRest(double x0, double x1, double cy, double numberY, int count) {
    add(RectItem(x0, cy - 0.5, x1 - x0, 1.0));
    line(x0, cy - 1, x0, cy + 1, _thinT);
    line(x1, cy - 1, x1, cy + 1, _thinT);
    final digits = '$count'.split('');
    var x = (x0 + x1) / 2 - digits.length * 0.9;
    for (final d in digits) {
      glyph('timeSig$d', x, numberY);
      x += 1.8;
    }
  }

  /// Wiederholungszeichen (Prozent) mitten im Takt; das für zwei Takte steht
  /// auf dem Taktstrich dazwischen.
  void _simileMark(_Meas m, int j, double cy) {
    final start = j == 0 ? _contentStart : m.x;
    final end = m.x + m.w;
    final String name;
    final double cx;
    if (m.simile == 1) {
      name = 'repeat1Bar';
      cx = (start + end) / 2;
    } else if (m.simile == 2) {
      name = 'repeat2Bars';
      final next = j + 1 < s.measures.length ? s.measures[j + 1] : null;
      cx = next != null && next.simile == 3 ? end : (start + end) / 2;
    } else {
      return;
    }
    final g = Glyphs.get(name);
    glyph(name, cx - g.right / 2, cy + (g.top + g.bottom) / 2);
  }

  void _repeatStart(double x, double y0, double y1) {
    line(x + _thickT / 2, y0, x + _thickT / 2, y1, _thickT);
    final tx = x + _thickT + _barSep + _thinT / 2;
    line(tx, y0, tx, y1, _thinT);
    final mid = (y0 + y1) / 2;
    final d = (y1 - y0) <= 4.01 ? 0.5 : 0.75;
    glyph('repeatDot', tx + 0.3, mid - d);
    glyph('repeatDot', tx + 0.3, mid + d);
  }

  void _barline(double x, double y0, double y1, _Meas m, bool isLast) {
    final mid = (y0 + y1) / 2;
    final d = (y1 - y0) <= 4.01 ? 0.5 : 0.75;
    if (m.mb.hasRepeatEnd) {
      line(x - _thickT / 2, y0, x - _thickT / 2, y1, _thickT);
      final tx = x - _thickT - _barSep - _thinT / 2;
      line(tx, y0, tx, y1, _thinT);
      glyph('repeatDot', tx - 0.3 - 0.4, mid - d);
      glyph('repeatDot', tx - 0.3 - 0.4, mid + d);
      if (m.mb.repeatEnd > 2 && y0 == 0) {
        text('×${m.mb.repeatEnd}', x, y0 - 0.7, TextRole.small, _smallSize, align: TextAlign.right);
      }
    } else if (isLast) {
      line(x - _thickT / 2, y0, x - _thickT / 2, y1, _thickT);
      line(x - _thickT - _barSep - _thinT / 2, y0, x - _thickT - _barSep - _thinT / 2, y1, _thinT);
    } else if (m.mb.doubleBar) {
      line(x - _thinT / 2, y0, x - _thinT / 2, y1, _thinT);
      line(x - _thinT * 1.5 - _barSep, y0, x - _thinT * 1.5 - _barSep, y1, _thinT);
    } else {
      line(x - _thinT / 2, y0, x - _thinT / 2, y1, _thinT);
    }
  }

  // ── Hälse und Balken ──

  void _stemsAndBeams() {
    // Hälse ohne Balken
    for (final ev in events) {
      if (ev.isRest || ev.heads.isEmpty) continue;
      final up = ev.stemUp;
      final anchor = up
          ? (Glyphs.get(ev.heads.first.glyph).anchors['stemUpSE']?.y ?? 0.168)
          : (Glyphs.get(ev.heads.first.glyph).anchors['stemDownNW']?.y ?? -0.168);
      if (up) {
        ev.stemBase = ev.bottom - anchor;
        var tip = ev.top - 3.5 - math.max(0, ev.value.flagCount - 1) * 0.6;
        if (ev.beat.slashed) tip = ev.top - anchor - 3.0;
        ev.stemTip = math.min(tip, 2.0);
      } else {
        ev.stemBase = ev.top - anchor;
        var tip = ev.bottom + 3.5 + math.max(0, ev.value.flagCount - 1) * 0.6;
        if (ev.beat.slashed) tip = ev.bottom - anchor + 3.0;
        ev.stemTip = math.max(tip, 2.0);
      }
    }
    // Balken
    for (final m in s.measures) {
      for (final g in m.beams) {
        _beamGroup(g);
      }
    }
    // Zeichnen
    for (final ev in events) {
      if (ev.isRest || ev.heads.isEmpty || !ev.hasStem) continue;
      final x = ev.stemX;
      line(x, ev.stemBase, x, ev.stemTip, _stemT);
      if (ev.beam == null && ev.value.hasFlag) {
        final n = ev.value.flagCount;
        final name = switch (n) {
          1 => 'flag8th',
          2 => 'flag16th',
          3 => 'flag32nd',
          4 => 'flag64th',
          _ => 'flag128th',
        };
        if (ev.stemUp) {
          final g = Glyphs.get('${name}Up');
          final a = g.anchors['stemUpNW'] ?? const Pt(0, 0);
          glyph('${name}Up', x - _stemT / 2 - a.x, ev.stemTip + a.y);
        } else {
          final g = Glyphs.get('${name}Down');
          final a = g.anchors['stemDownSW'] ?? const Pt(0, 0);
          glyph('${name}Down', x - _stemT / 2 - a.x, ev.stemTip + a.y);
        }
      }
    }
  }

  void _beamGroup(_BeamGroup g) {
    final evs = g.evs;
    final up = g.up;
    final first = evs.first, last = evs.last;
    final x1 = first.stemX, x2 = last.stemX;
    final dxTotal = (x2 - x1).abs() < 0.01 ? 1.0 : x2 - x1;
    // Neigung aus den äusseren Köpfen, gedämpft und begrenzt
    final yFirst = up ? first.top : first.bottom;
    final yLast = up ? last.top : last.bottom;
    var slopeDy = ((yLast - yFirst) * 0.5).clamp(-1.0, 1.0);
    if (evs.length > 2) {
      // Innere Noten weiter aussen als die Enden: waagrecht
      final inner = evs.sublist(1, evs.length - 1);
      final extreme = up ? inner.map((e) => e.top).reduce(math.min) : inner.map((e) => e.bottom).reduce(math.max);
      if (up ? extreme < math.min(yFirst, yLast) : extreme > math.max(yFirst, yLast)) slopeDy = 0;
    }
    final maxFlags = evs.map((e) => e.value.flagCount).reduce(math.max);
    final minLen = 3.25 + math.max(0, maxFlags - 2) * (_beamT + _beamGap);
    // Startwert so wählen, dass jeder Hals mindestens minLen lang ist
    double beamAt(double start, double x) => start + slopeDy * (x - x1) / dxTotal;
    double start;
    if (up) {
      start = double.infinity;
      for (final ev in evs) {
        final need = ev.top - minLen - slopeDy * (ev.stemX - x1) / dxTotal;
        start = math.min(start, need);
      }
      // Hälse reichen mindestens bis zur Mittellinie
      start = math.min(start, 2.0 - math.max(0, slopeDy));
    } else {
      start = -double.infinity;
      for (final ev in evs) {
        final need = ev.bottom + minLen - slopeDy * (ev.stemX - x1) / dxTotal;
        start = math.max(start, need);
      }
      start = math.max(start, 2.0 - math.min(0, slopeDy));
    }
    for (final ev in evs) {
      ev.stemTip = beamAt(start, ev.stemX);
    }
    // Hauptbalken
    final bx1 = x1 - _stemT / 2, bx2 = x2 + _stemT / 2;
    add(beam(bx1, beamAt(start, bx1), bx2, beamAt(start, bx2), _beamT, down: up));
    // Weitere Balken (Sechzehntel usw.)
    for (var level = 2; level <= maxFlags; level++) {
      final off = (level - 1) * (_beamT + _beamGap) * (up ? 1 : -1);
      var k = 0;
      while (k < evs.length) {
        if (evs[k].value.flagCount < level) {
          k++;
          continue;
        }
        var j = k;
        while (j + 1 < evs.length && evs[j + 1].value.flagCount >= level) {
          j++;
        }
        double xa, xb;
        if (j > k) {
          xa = evs[k].stemX - _stemT / 2;
          xb = evs[j].stemX + _stemT / 2;
        } else {
          // Einzelne kurze Note: Stummel zum Nachbarn hin
          final ev = evs[k];
          final toLeft =
              k == evs.length - 1 || (k > 0 && ev.beat.duration.dots == 0 && evs[k - 1].beat.duration.dots > 0);
          if (toLeft) {
            xb = ev.stemX + _stemT / 2;
            xa = xb - 1.1;
          } else {
            xa = ev.stemX - _stemT / 2;
            xb = xa + 1.1;
          }
        }
        add(beam(xa, beamAt(start, xa) + off, xb, beamAt(start, xb) + off, _beamT, down: up));
        k = j + 1;
      }
    }
  }

  // ── Noten und Pausen ──

  void _notes(_Ev ev) {
    if (ev.isRest) return _hidden(ev.beat.hidden.contains('rest'), () => _rest(ev));
    _note(ev);
  }

  void _rest(_Ev ev) {
    final x = ev.x;
    if (ev.fullBarRest) {
      final m = s.measures.firstWhere((m) => m.index == ev.bar);
      final start = m == s.measures.first ? _contentStart : m.x;
      final mid = (start + m.x + m.w) / 2;
      var y = 1.0;
      if (ev.voiceCount > 1) y += ev.voice.isEven ? -2 : 2;
      glyph('restWhole', mid - Glyphs.get('restWhole').right / 2, y);
      return;
    }
    final v = ev.value;
    final name = switch (v) {
      NoteValue.doubleWhole => 'restDoubleWhole',
      NoteValue.whole => 'restWhole',
      NoteValue.half => 'restHalf',
      NoteValue.quarter => 'restQuarter',
      NoteValue.eighth => 'rest8th',
      NoteValue.sixteenth => 'rest16th',
      NoteValue.thirtySecond => 'rest32nd',
      NoteValue.sixtyFourth => 'rest64th',
      NoteValue.hundredTwentyEighth => 'rest128th',
    };
    var y = v == NoteValue.whole || v == NoteValue.doubleWhole ? 1.0 : 2.0;
    if (ev.voiceCount > 1) y += ev.voice.isEven ? -2 : 2;
    glyph(name, x, y);
    for (var d = 0; d < ev.beat.duration.dots; d++) {
      glyph('augmentationDot', x + Glyphs.get(name).right + 0.3 + d * 0.5, 1.5);
    }
  }

  void _note(_Ev ev) {
    final x = ev.x;
    _graceNotes(ev);
    // Hilfslinien
    final hw = ev.headW;
    var minX = x + ev.heads.map((h) => h.dx).reduce(math.min);
    var maxX = x + hw + ev.heads.map((h) => h.dx).reduce(math.max);
    for (final h in ev.heads) {
      if (h.y <= -1) {
        for (var ly = -1.0; ly >= h.y - 0.01; ly -= 1) {
          line(minX - _ledgerExt, ly, maxX + _ledgerExt, ly, _ledgerT);
        }
      }
      if (h.y >= 5) {
        for (var ly = 5.0; ly <= h.y + 0.01; ly += 1) {
          line(minX - _ledgerExt, ly, maxX + _ledgerExt, ly, _ledgerT);
        }
      }
    }
    for (final h in ev.heads) {
      glyph(h.glyph, x + h.dx, h.y);
      if (h.accidental != null) {
        glyph(h.accidental!, x + h.accX, h.y);
        if (h.courtesy) {
          glyph('accidentalParensLeft', x + h.accX - Engraver._parenL - 0.05, h.y);
          glyph('accidentalParensRight', x + h.accX + Glyphs.get(h.accidental!).right + 0.05, h.y);
        }
      }
      if (h.note?.ghost ?? false) {
        glyph('accidentalParensLeft', x + h.dx - 0.55, h.y);
        glyph('accidentalParensRight', x + h.dx + h.width + 0.1, h.y);
      }
      final f = h.note?.leftFinger ?? 0;
      if (f != 0) glyph(Engraver._leftFingerGlyph(f), x + h.fingerX, h.y + 0.39, scale: _fingerScale);
    }
    // Hineingleiten und Hinausgleiten: kurze schräge Striche am Kopf
    for (final h in ev.heads) {
      final sl = h.note?.slide ?? 0;
      if (sl & 60 == 0) continue;
      final hx = x + h.dx, hw = h.width;
      if (sl & 4 != 0) line(hx + hw + 0.25, h.y - 0.1, hx + hw + 1.6, h.y + 0.9, 0.13);
      if (sl & 8 != 0) line(hx + hw + 0.25, h.y + 0.1, hx + hw + 1.6, h.y - 0.9, 0.13);
      final left = hx - (h.accidental != null ? -h.accX + 0.3 : 0) - 0.25;
      if (sl & 16 != 0) line(left - 1.35, h.y + 0.9, left, h.y + 0.1, 0.13);
      if (sl & 32 != 0) line(left - 1.35, h.y - 0.9, left, h.y - 0.1, 0.13);
    }
    // Gebrochener Akkord: Wellenlinie links der Köpfe
    if (ev.beat.arpeggio != 0 && ev.heads.isNotEmpty) {
      final ys = ev.heads.map((h) => h.y);
      final minAcc = ev.heads.map((h) => h.accidental != null ? h.accX : 0.0).reduce(math.min);
      _arpeggioLine(x + minAcc - 0.7, ys.reduce(math.min) - 0.6, ys.reduce(math.max) + 0.6, ev.beat.arpeggio);
    }
    // Punkte
    final dots = ev.beat.duration.dots;
    if (dots > 0) {
      var dx = x + ev.heads.map((h) => h.dx + h.width).reduce(math.max) + 0.35;
      if (ev.stemUp && ev.hasStem && ev.beam == null && ev.value.hasFlag) dx += 0.8;
      final ys = <double>{};
      for (final h in ev.heads) {
        var y = h.y;
        if ((y - y.roundToDouble()).abs() < 0.01) y -= 0.5;
        ys.add(y);
      }
      for (final y in ys) {
        for (var d = 0; d < dots; d++) {
          glyph('augmentationDot', dx + d * 0.5, y);
        }
      }
    }
    // Artikulation (gegenüber dem Hals)
    final acc = ev.beat.notes.fold(0, (a, n) => a | n.accent);
    if (acc != 0) {
      final cx = x + hw / 2;
      final below = ev.stemUp;
      var y = below ? math.max(ev.bottom + 1.0, 4.6) : math.min(ev.top - 1.0, -0.6);
      void art(String base) {
        final name = '$base${below ? 'Below' : 'Above'}';
        final g = Glyphs.get(name);
        glyph(name, cx - g.right / 2, below ? y + g.top : y + g.bottom);
        y += below ? g.height + 0.3 : -(g.height + 0.3);
      }

      if (acc & 1 != 0) art('articStaccato');
      if (acc & 16 != 0) art('articTenuto');
      if (acc & 8 != 0) art('articAccent');
      if (acc & 4 != 0) art('articMarcato');
    }
    _aboveNote(ev);
    _tremolo(ev);
  }

  /// Platz über einer Note (unter dem Notenkopf bzw. der Halsspitze nach oben).
  static double _clearAbove(_Ev ev) {
    var y = math.min(ev.top - 1.0, -0.6);
    if (ev.stemUp && ev.hasStem) y = math.min(y, ev.stemTip - 0.6);
    return y;
  }

  /// Gemeinsame Linie für alle Anschlagszeichen der Zeile (über der höchsten
  /// Note bzw. Halsspitze), damit Auf- und Abschläge sauber in einer Reihe stehen.
  late final double _strokeLine = events
      .where((ev) => ev.voice == 0 && ev.beat.pickStroke != 0)
      .fold(-0.6, (y, ev) => math.min(y, _clearAbove(ev)));

  /// Anschlag (auf/ab), Fermate und – ohne Tabulatur – Vibrato über der Note.
  void _aboveNote(_Ev ev) {
    var y = _clearAbove(ev);
    final cx = ev.x + ev.headW / 2;
    if (ev.beat.pickStroke != 0) {
      final name = ev.beat.pickStroke > 0 ? 'stringsDownBow' : 'stringsUpBow';
      final g = Glyphs.get(name);
      y = _strokeLine;
      // Beide Zeichen stehen auf ihrer Grundlinie: gleiche Unterkante
      glyph(name, cx - g.right / 2, y);
      y -= g.height + 0.4;
    }
    if (ev.beat.fermata) {
      final g = Glyphs.get('fermataAbove');
      glyph('fermataAbove', cx - g.right / 2, y);
      y -= g.height + 0.3;
    }
    final end = ev.nextInVoice != null && inSystem(ev.nextInVoice!) ? ev.nextInVoice!.x - 0.4 : ev.x + 3.0;
    if (!e._tab && ev.beat.notes.any((n) => n.vibrato)) {
      add(_wavy(ev.x, end, y - 0.3));
      y -= 1.0;
    }
    if (!e._tab && ev.beat.notes.any((n) => n.wideVibrato)) {
      add(_wavy(ev.x, end, y - 0.5, wide: true));
      y -= 1.3;
    }
    // Triller: „tr“ und Wellenlinie bis zum nächsten Schlag
    if (ev.beat.notes.any((n) => n.trill != 0)) {
      final g = Glyphs.get('ornamentTrill');
      glyph('ornamentTrill', ev.x, y);
      final wx = ev.x + g.right + 0.2;
      if (end > wx + 0.8) add(_wavy(wx, end, y - 0.45));
      y -= g.height + 0.4;
    }
    if (ev.beat.fade != 0) {
      _fadeMark(cx, y - 0.4, ev.beat.fade);
      y -= 1.3;
    }
    // Ohne Tabulatur stehen die Gitarren-Hinweise über den Noten
    if (!e._tab) {
      final labels = _labels(ev);
      final n = ev.beat.nudges['labels'] ?? Nudge.zero;
      final start = items.length;
      _ghost = ev.beat.hidden.contains('labels');
      for (final t in labels) {
        styled('technique', t, cx, y, TextRole.technique, align: TextAlign.center);
        y -= 1.3;
      }
      _ghost = false;
      if (labels.isNotEmpty) _nudged(start, _beatRef(ev, 'labels'), labels.join(' '), n, cx, _lineTop);
    }
    _fingerings(ev, cx, y);
  }

  /// Saitennummern im Kreis und Fingersätze der Anschlagshand (p i m a c) über dem Schlag,
  /// der höchste Ton zuoberst. Gibt die neue Oberkante zurück.
  double _fingerings(_Ev ev, double cx, double y) {
    final start = items.length, y0 = y;
    _ghost = ev.beat.hidden.contains('finger');
    y = _fingeringItems(ev, cx, y);
    _ghost = false;
    if (items.length == start) return y;
    // Von Hand verschoben: erst nachträglich, damit die Zeile gleich hoch bleibt
    final n = ev.beat.nudges['finger'] ?? Nudge.zero;
    if (!n.isZero) {
      for (var i = start; i < items.length; i++) {
        items[i] = shift(items[i], n.dx, n.dy);
      }
    }
    handles.add(
      Engraver.handleFor(
        _beatRef(ev, 'finger'),
        _de ? 'Fingersatz' : 'Fingering',
        cx - 0.75 + n.dx,
        y + 0.2 + n.dy,
        cx + 0.75 + n.dx,
        y0 + n.dy,
        ev.x,
        _lineTop,
        n,
      ),
    );
    return y;
  }

  double _fingeringItems(_Ev ev, double cx, double y) {
    final notes = [...ev.beat.notes]..sort((a, b) => a.pitch.midi.compareTo(b.pitch.midi));
    final strings = track.staff.stringCount;
    for (final n in notes) {
      if (!n.stringNumber || n.string == null || strings == 0) continue;
      const r = 0.62;
      final cy = y - r - 0.15;
      add(PathItem(ring(cx, cy, r, 0.11)));
      final name = 'fingering${(strings - n.string!).clamp(0, 6)}';
      const sc = 0.7;
      final g = Glyphs.get(name);
      glyph(name, cx - g.right * sc / 2, cy + g.height * sc / 2, scale: sc);
      y = cy - r - 0.3;
    }
    for (final n in notes) {
      if (n.rightFinger == 0) continue;
      final name = Engraver._rightFingerGlyph(n.rightFinger);
      final g = Glyphs.get(name);
      glyph(name, cx - g.right * _fingerScale / 2, y - 0.15, scale: _fingerScale);
      y -= g.top * _fingerScale + 0.45;
    }
    return y;
  }

  /// Wellenlinie (Vibrato) von x1 bis x2.
  PathItem _wavy(double x1, double x2, double y, {bool wide = false}) {
    final step = wide ? 0.6 : 0.35, amp = wide ? 0.5 : 0.28;
    final c = <double>[0, x1, y];
    var x = x1;
    var up = true;
    while (x + step <= x2) {
      x += step;
      c.addAll([1, x, y + (up ? -amp : amp)]);
      up = !up;
    }
    return PathItem(c, fill: false, thickness: wide ? 0.22 : 0.16);
  }

  /// Senkrechte Wellenlinie (gebrochener Akkord) von [y1] bis [y2] bei [x], mit Pfeil.
  void _arpeggioLine(double x, double y1, double y2, int dir) {
    final c = <double>[0, x, y2];
    var y = y2;
    var left = true;
    while (y - 0.35 >= y1) {
      y -= 0.35;
      c.addAll([1, x + (left ? -0.22 : 0.22), y]);
      left = !left;
    }
    add(PathItem(c, fill: false, thickness: 0.14));
    final name = dir > 0 ? 'arrowheadBlackUp' : 'arrowheadBlackDown';
    final g = Glyphs.get(name);
    const sc = 0.6;
    glyph(name, x - g.right * sc / 2, dir > 0 ? y1 + 0.1 : y2 + g.height * sc - 0.1, scale: sc);
  }

  /// Kleine Gabel für Ein-/Ausblenden (1/2) bzw. An- und Abschwellen (3), mitten bei [cx].
  void _fadeMark(double cx, double y, int fade) {
    const h = 0.32;
    void opening(double x1, double x2) {
      line(x1, y, x2, y - h, 0.11);
      line(x1, y, x2, y + h, 0.11);
    }

    switch (fade) {
      case 1:
        opening(cx - 0.8, cx + 0.8);
      case 2:
        opening(cx + 0.8, cx - 0.8);
      case 3:
        opening(cx - 1.2, cx);
        opening(cx + 1.2, cx);
    }
  }

  /// Gitarren-Hinweise als kurzer Text (A.H., P.H., S, P, rasg., w/bar).
  List<String> _labels(_Ev ev, {bool trill = false}) {
    final ns = ev.beat.notes;
    final w = ev.beat.whammy;
    final half = w.abs() == 1 ? '½' : (w.abs().isOdd ? '${w.abs() ~/ 2}½' : '${w.abs() ~/ 2}');
    return [
      if (ns.any((n) => n.harmonic && n.harmonicType == 1)) 'A.H.',
      if (ns.any((n) => n.harmonic && n.harmonicType == 2)) 'P.H.',
      if (ns.any((n) => n.slap)) 'S',
      if (ns.any((n) => n.pop)) 'P',
      if (ev.beat.rasgueado) 'rasg.',
      if (trill && ns.any((n) => n.trill != 0)) 'tr',
      if (w != 0) 'w/bar −$half',
    ];
  }

  /// Tremolo-Picking: schräge Striche am Hals (bei Ganzen über dem Kopf).
  void _tremolo(_Ev ev) {
    final n = ev.beat.tremolo;
    if (n <= 0 || ev.heads.isEmpty) return;
    final cx = ev.hasStem ? ev.stemX : ev.x + ev.headW / 2;
    final up = ev.stemUp;
    // Mitte zwischen Kopf und Halsende (bzw. über dem Kopf ohne Hals)
    final yMid = ev.hasStem ? (ev.stemBase + ev.stemTip) / 2 : ev.top - 1.6;
    for (var k = 0; k < n; k++) {
      final yy = yMid + (k - (n - 1) / 2) * 0.75 * (up ? 1 : -1);
      add(
        PathItem([0, cx - 0.6, yy + 0.25, 1, cx + 0.6, yy - 0.15, 1, cx + 0.6, yy - 0.45, 1, cx - 0.6, yy - 0.05, 4]),
      );
    }
  }

  /// Kleine Noten mit Querstrich vor dem Schlag, mit Bogen zur Hauptnote.
  void _graceNotes(_Ev ev) {
    if (ev.graces.isEmpty) return;
    final top = e._topDiatonic(track.bars[ev.bar].clef);
    final start = ev.col.x - ev.col.accW + 0.25;
    final head = Glyphs.get('noteheadBlack');
    final hw = head.right * _graceScale;
    for (var k = 0; k < ev.graces.length; k++) {
      final g = ev.graces[k];
      final x = start + k * _graceStep;
      final ys = [for (final n in g.notes) (top - e._shown(n, ev.bar).diatonic + 7 * ev.beat.ottava) / 2]..sort();
      if (ys.isEmpty) continue;
      // Hilfslinien
      for (final y in ys) {
        for (var ly = -1.0; ly >= y - 0.01; ly -= 1) {
          line(x - 0.25, ly, x + hw + 0.25, ly, _ledgerT * 0.8);
        }
        for (var ly = 5.0; ly <= y + 0.01; ly += 1) {
          line(x - 0.25, ly, x + hw + 0.25, ly, _ledgerT * 0.8);
        }
      }
      for (var i = 0; i < g.notes.length; i++) {
        final n = g.notes[i];
        final y = (top - e._shown(n, ev.bar).diatonic + 7 * ev.beat.ottava) / 2;
        glyph(n.dead ? 'noteheadXBlack' : 'noteheadBlack', x, y, scale: _graceScale);
      }
      // Hals nach oben mit Fähnchen und Querstrich
      final sx = x + hw - _stemT * 0.4;
      final tip = ys.first - 2.6;
      line(sx, ys.last - 0.12, sx, tip, _stemT * 0.8);
      final flag = Glyphs.get('flag8thUp');
      final a = flag.anchors['stemUpNW'] ?? const Pt(0, 0);
      glyph('flag8thUp', sx - _stemT * 0.4 - a.x * _graceScale, tip + a.y * _graceScale, scale: _graceScale);
      if (g.grace == GraceType.beforeBeat) line(sx - 0.55, tip + 1.7, sx + 0.8, tip + 0.6, 0.12);
      // Bogen zur Hauptnote
      if (k == ev.graces.length - 1 && ev.heads.isNotEmpty) {
        final yb = math.max(ys.last, ev.bottom) + 0.7;
        final x2 = ev.x + ev.heads.map((h) => h.dx).reduce(math.min) + 0.4;
        if (x2 > x + 0.6) add(arc(x + hw / 2, ys.last + 0.6, x2, yb, up: false, height: 0.5, thickness: 0.18));
      }
    }
  }

  // ── Haltebögen ──

  void _ties() {
    for (final ev in events) {
      for (final t in ev.tiesOut) {
        final up = _tieUp(ev, t.fromHead);
        final y = t.fromHead.y + (up ? -0.6 : 0.6);
        final x1 = ev.x + t.fromHead.dx + t.fromHead.width + 0.12;
        if (inSystem(t.to)) {
          final x2 = t.to.x + t.toHead.dx - 0.12;
          if (x2 > x1) add(arc(x1, y, x2, y, up: up));
        } else {
          add(arc(x1, y, s.x1 - 0.3, y, up: up));
        }
      }
      for (final t in ev.tiesIn) {
        if (inSystem(t.from)) continue;
        final up = _tieUp(t.from, t.fromHead);
        final y = t.toHead.y + (up ? -0.6 : 0.6);
        final x2 = ev.x + t.toHead.dx - 0.12;
        final x1 = math.max(_contentStart - 1.0, x2 - 3.0);
        if (x2 > x1) add(arc(x1, y, x2, y, up: up));
      }
    }
  }

  // ── Bindebögen (Phrasierung) ──

  void _slurs() {
    for (final ev in events) {
      final to = ev.slurTo;
      if (to != null && !ev.isRest) _slur(ev, to);
      final from = ev.slurFrom;
      if (from != null && !inSystem(from) && !ev.isRest) _slur(from, ev);
    }
  }

  /// Ein Bogen von [a] bis [b]; liegt eines ausserhalb der Zeile, beginnt bzw. endet er am Rand.
  void _slur(_Ev a, _Ev b) {
    final span = <_Ev>[];
    for (_Ev? e = a; e != null; e = e.nextInVoice) {
      if (!e.isRest) span.add(e);
      if (e == b || span.length > 200) break;
    }
    // Alle Hälse oben → Bogen unten (auf der Seite der Köpfe); gemischt oder unten → oben
    final ups = span.where((e) => e.hasStem && e.stemUp).length;
    final downs = span.where((e) => e.hasStem && !e.stemUp).length;
    final up = ups + downs == 0 ? a.top < 2 : downs * 2 >= ups;
    double yOf(_Ev e) {
      if (up) {
        var y = e.top - 0.75;
        if (e.hasStem && e.stemUp) y = math.min(y, e.stemTip - 0.45);
        return y;
      }
      var y = e.bottom + 0.75;
      if (e.hasStem && !e.stemUp) y = math.max(y, e.stemTip + 0.45);
      return y;
    }

    final aIn = inSystem(a), bIn = inSystem(b);
    if (!aIn && !bIn) return;
    double x1, y1, x2, y2;
    if (aIn) {
      x1 = a.x + a.headW / 2;
      y1 = yOf(a);
    } else {
      x1 = _contentStart - 0.4;
      y1 = yOf(b);
    }
    if (bIn) {
      x2 = b.x + b.headW / 2;
      y2 = yOf(b);
    } else {
      x2 = s.x1 - 0.3;
      y2 = y1;
    }
    if (x2 - x1 < 0.8) return;
    // Noten dazwischen nicht berühren: Bogen so hoch wie nötig
    var h = ((x2 - x1) * 0.12).clamp(0.5, 1.6).toDouble();
    for (final m in span) {
      if (m == a || m == b || !inSystem(m)) continue;
      final xm = m.x + m.headW / 2;
      final t = (xm - x1) / (x2 - x1);
      if (t <= 0.02 || t >= 0.98) continue;
      final line = y1 + (y2 - y1) * t;
      final need = yOf(m);
      final deficit = up ? line - need : need - line;
      if (deficit > 0) h = math.max(h, deficit / (4 * t * (1 - t)) + 0.25);
    }
    final start = items.length;
    _hidden(a.beat.hidden.contains('slur'), () {
      add(arc(x1, y1, x2, y2, up: up, height: math.min(h, 4.0), thickness: 0.2));
    });
    // Verschiebbar am Anfang des Bogens (nur in der Zeile, in der er beginnt)
    if (aIn) {
      final n = a.beat.nudges['slur'] ?? Nudge.zero;
      _nudged(start, _beatRef(a, 'slur'), up ? '⌒' : '‿', n, a.x, up ? a.top : a.bottom);
    }
  }

  bool _tieUp(_Ev ev, _Head h) {
    if (ev.heads.length > 1) {
      final idx = ev.heads.indexOf(h);
      return idx < ev.heads.length / 2;
    }
    return !ev.stemUp || !ev.hasStem && h.y < 2;
  }

  // ── Legato (Hammer-on/Pull-off) und Slides in den Noten ──

  void _legatoAndSlides() {
    for (final ev in events) {
      final next = ev.nextInVoice;
      for (final h in ev.heads) {
        final n = h.note;
        if (n == null) continue;
        _Head? target;
        if (next != null && (n.hammerOrigin || n.slide & 3 != 0)) {
          for (final h2 in next.heads) {
            if (h2.note?.string == n.string) target = h2;
          }
        }
        if (n.hammerOrigin) {
          final up = !ev.stemUp;
          final y = h.y + (up ? -0.9 : 0.9);
          final x1 = ev.x + h.dx + h.width / 2;
          if (next != null && target != null && inSystem(next)) {
            final x2 = next.x + target.dx + target.width / 2;
            if (x2 > x1) add(arc(x1, y, x2, target.y + (up ? -0.9 : 0.9), up: up));
          } else {
            add(arc(x1, y, s.x1 - 0.3, y, up: up));
          }
        }
        if (n.slide & 3 != 0) {
          final x1 = ev.x + h.dx + h.width + 0.25;
          if (next != null && target != null && inSystem(next)) {
            final x2 = next.x + target.dx - 0.25 - (target.accidental != null ? -target.accX : 0);
            if (x2 > x1) line(x1, h.y, x2, target.y, 0.14);
          }
        }
      }
    }
  }

  // ── n-tolen ──

  void _tuplets({double? belowY}) {
    for (final m in s.measures) {
      for (final voice in belowY == null ? m.voices : m.voices.take(1)) {
        var k = 0;
        while (k < voice.length) {
          final t = voice[k].beat.duration.tuplet;
          if (t == null) {
            k++;
            continue;
          }
          // Gruppe: so viele Schläge, bis die n-tole voll ist
          var total = Fraction.zero;
          final full = voice[k].beat.duration.value.length.scale(t.normal);
          var j = k;
          while (j < voice.length && voice[j].beat.duration.tuplet?.actual == t.actual) {
            total = total + voice[j].beat.duration.length;
            j++;
            if (total >= full) break;
          }
          final group = voice.sublist(k, j);
          final notes = group.where((ev) => !ev.isRest && ev.heads.isNotEmpty).toList();
          final up = notes.isEmpty ? true : notes.first.stemUp;
          final xa = group.first.x, xb = group.last.x + group.last.headW;
          double y;
          if (belowY != null) {
            y = belowY;
          } else if (notes.isEmpty) {
            y = up ? -1.0 : 5.5;
          } else if (up) {
            y = notes.map((ev) => math.min(ev.stemTip, ev.top)).reduce(math.min) - 1.6;
          } else {
            y = notes.map((ev) => math.max(ev.stemTip, ev.bottom)).reduce(math.max) + 0.4;
          }
          final digits = '${t.actual}'.split('');
          var w = 0.0;
          for (final d in digits) {
            w += Glyphs.get('tuplet$d').right;
          }
          var x = (xa + xb) / 2 - w / 2;
          for (final d in digits) {
            glyph('tuplet$d', x, y + 1.2);
            x += Glyphs.get('tuplet$d').right;
          }
          k = j;
        }
      }
    }
  }

  // ── Über dem System: Häuser, Akkorde, Text, Formteile, Tempo ──

  void _above(double notesTop) {
    var rowTop = math.min(notesTop, -1.0);
    // 8va und 15ma gleich über den Noten
    final up = _ottavaRuns(above: true);
    if (up.isNotEmpty) {
      final y = math.min(rowTop - 0.8, -2.2);
      for (final (x1, x2, o) in up) {
        _ottavaLine(x1, x2, y, o);
      }
      rowTop = math.min(top, y - 2.0);
    }
    // Häuser
    final hasVolta = e._topStaff && s.measures.any((m) => m.mb.endings.isNotEmpty);
    if (hasVolta) {
      final vy = math.min(rowTop - 1.0, -2.2);
      _voltas(vy);
      rowTop = math.min(top, vy - 1.0);
    }
    // P.M. und let ring ohne Tabulatur: eine Reihe über den Noten (sonst stehen sie über der Tab)
    if (!e._tab && events.any((ev) => ev.beat.notes.any((n) => n.palmMuted || n.letRing))) {
      final two = _techniqueTwoRows();
      final y = math.min(rowTop - 0.9, -1.4);
      _techniqueLines(y, twoRows: two);
      rowTop = math.min(top, y - (two ? 2.6 : 1.2));
    }
    // Akkordsymbole (und auf Wunsch kleine Griffbilder darüber)
    final chordEvs = events.where((ev) => ev.voice == 0 && ev.beat.chordId != null).toList();
    if (chordEvs.isNotEmpty) {
      final style = e.score.chordStyle;
      final withDiagrams = e._inlineDiagrams;
      final showText = !withDiagrams || style.show == 2;
      // Griffbilder stehen unten in der Reihe, die Namen darüber
      final diagTop = rowTop - 0.7 - e._inlineH;
      final y = withDiagrams ? diagTop - 0.7 : rowTop - 0.9;
      var lastEnd = -double.infinity;
      var newTop = withDiagrams ? diagTop : rowTop;
      for (final ev in chordEvs) {
        final parts = e._chordParts(ev.beat.chordId!);
        if (parts.isEmpty) continue;
        final def = track.chords[ev.beat.chordId!];
        final diagram = withDiagrams && def != null ? e._diagramFor(def) : null;
        var base = ev.x;
        if (base < lastEnd + 0.6) base = lastEnd + 0.6;
        final n = ev.beat.nudges['chord'] ?? Nudge.zero;
        final x0 = base + n.dx, cy = y + n.dy;
        var right = x0, hTop = double.infinity, hBottom = -double.infinity;
        _nudge = n;
        final hiddenChord = ev.beat.hidden.contains('chord');
        _ghost = hiddenChord;
        if (showText || diagram == null) {
          final st = e._st('chord', own: ev.beat.looks['chord']);
          final d = drawChord(
            parts,
            x0,
            cy,
            st.size,
            e.measurer,
            bold: st.bold,
            italic: st.italic,
            underline: st.underline,
          );
          for (final it in d.items) {
            add(it);
          }
          right = x0 + d.width;
          hTop = d.top;
          hBottom = cy + st.size * 0.25;
          if (!hiddenChord) newTop = math.min(newTop, d.top - n.dy);
        }
        if (diagram != null) {
          final tmp = PageDisplay(0, 0);
          final gx = x0 + 0.3;
          final top = diagTop + n.dy;
          e._diagram(tmp, '', diagram, gx, top, 1.0, e._inlineSs, e._inlineFs, Engraver._inlineFrets, k: e._inlineK);
          for (final it in tmp.items) {
            add(it);
          }
          right = math.max(right, gx + (diagram.stringCount - 1) * e._inlineSs);
          if (!hiddenChord || e.options.showHidden) {
            handles.add(
              Engraver.handleFor(
                LayoutRef('diagram', track: e.trackIndex),
                def!.name,
                gx - 0.4,
                top,
                gx + (diagram.stringCount - 1) * e._inlineSs + 0.4,
                top + e._inlineH,
                gx,
                top,
                Nudge.zero,
              ),
            );
          }
          hTop = math.min(hTop, top);
          hBottom = math.max(hBottom, top + e._inlineH);
        }
        _ghost = false;
        _nudge = Nudge.zero;
        if (hiddenChord && !e.options.showHidden) continue;
        lastEnd = base + (right - x0);
        handles.add(
          Engraver.handleFor(
            _beatRef(ev, 'chord'),
            '${_de ? 'Akkord' : 'Chord'} ${parts.map((p) => p.stack?.join('/') ?? p.text).join()}',
            x0,
            hTop,
            right,
            hBottom,
            ev.x,
            _lineTop,
            n,
          ),
        );
      }
      rowTop = newTop;
    }
    // Freier Text, Sprungzeichen
    final textEvs = events.where((ev) => ev.voice == 0 && ev.beat.text != null).toList();
    final jumps = s.measures.where((m) => e._topStaff && m.mb.directions.isNotEmpty).toList();
    // Swing ein bzw. aus, wo es wechselt
    final mbs = e.score.masterBars;
    final swings = s.measures
        .where((m) => e._topStaff && mbs[m.index].swing != (m.index > 0 && mbs[m.index - 1].swing))
        .toList();
    if (textEvs.isNotEmpty || jumps.isNotEmpty || swings.isNotEmpty) {
      final y = rowTop - 0.6;
      // Texte, die sich berühren würden, rutschen eine Reihe höher (Ende jeder Reihe)
      final rowEnds = <double>[];
      for (final ev in textEvs) {
        final n = ev.beat.nudges['text'] ?? Nudge.zero;
        final own = ev.beat.looks['text'];
        final w = e._tw('text', ev.beat.text!, TextRole.text, own: own);
        var row = rowEnds.indexWhere((end) => ev.x > end + 0.8);
        if (row < 0) {
          rowEnds.add(0);
          row = rowEnds.length - 1;
        }
        rowEnds[row] = ev.x + w;
        final ry = y - row * e._textSz * 1.25;
        final it = e._ti('text', ev.beat.text!, ev.x + n.dx, ry + n.dy, TextRole.text, own: own);
        _nudge = n;
        final hiddenText = ev.beat.hidden.contains('text');
        _hidden(hiddenText, () => add(it));
        _nudge = Nudge.zero;
        if (hiddenText && !e.options.showHidden) continue;
        handles.add(e._textHandle(_beatRef(ev, 'text'), _de ? 'Text' : 'Text', it, ev.x, _lineTop, n));
      }
      for (final m in swings) {
        final label = m.mb.swing ? 'Swing' : (e.options.germanNoteNames ? 'Gerade' : 'Straight');
        styled('directions', label, m.x + 1.0, y, TextRole.text, bold: true, italic: false);
      }
      for (final m in jumps) {
        _directions(m, y);
      }
      rowTop = math.min(top, y - e._textSz * 0.8);
    }
    // Formteile und Tempo
    final sections = s.measures.where((m) => m.mb.section != null && m.mb.section!.label.isNotEmpty).toList();
    final tempos = e.score.tempos
        .where((t) => (t.visible || e.options.showHidden) && t.bar >= firstBar && t.bar <= lastBar)
        .toList();
    final ramps = e.score.ramps.where((r) => r.bar <= lastBar && r.endBar >= firstBar).toList();
    if (e._topStaff && (sections.isNotEmpty || tempos.isNotEmpty || ramps.isNotEmpty)) {
      final y = rowTop - 0.9;
      final ty = y;
      final tempoX = <int, double>{};
      for (final m in sections) {
        final label = m.mb.section!.label;
        final ax = (m == s.measures.first ? s.x0 : m.x) + 0.2;
        final own = m.mb.looks['section'];
        final sz = e._st('section', own: own).size;
        final w = e._tw('section', label, TextRole.section, own: own);
        final n = e.score.barNudge(e._view, m.index, 'section');
        final x = ax + n.dx, sy = y + n.dy;
        _nudge = n;
        final hiddenSection = m.mb.hidden.contains('section');
        _hidden(hiddenSection, () {
          add(RectItem(x - 0.4, sy - sz * 0.95, w + 0.8, sz * 1.35, fill: false, thickness: 0.14));
          styled('section', label, x, sy, TextRole.section, own: own);
        });
        _nudge = Nudge.zero;
        if (hiddenSection && !e.options.showHidden) continue;
        handles.add(
          Engraver.handleFor(
            LayoutRef('section', bar: m.index),
            '${_de ? 'Formteil' : 'Section'} $label',
            x - 0.4,
            sy - sz * 0.95,
            x + w + 0.4,
            sy + sz * 0.4,
            ax - 0.2,
            _lineTop,
            n,
          ),
        );
        tempoX[m.index] = ax + w + 1.6;
      }
      for (final t in tempos) {
        final m = s.measures.firstWhere((m) => m.index == t.bar);
        var x = tempoX[t.bar] ?? ((m == s.measures.first ? _contentStart : m.x) + 0.5);
        if (t.bar == firstBar && !tempoX.containsKey(t.bar)) x = _contentStart;
        final ax = x;
        final n = e.score.barNudge(e._view, t.bar, 'tempo');
        x += n.dx;
        final y = ty + n.dy;
        _nudge = n;
        _ghost = !t.visible;
        final tOwn = t.bar < e.score.masterBars.length ? e.score.masterBars[t.bar].looks['tempo'] : null;
        if (t.aTempo) {
          final w = styled('tempo', 'a tempo', x, y, TextRole.tempo, own: tOwn, italic: true, bold: false);
          _ghost = false;
          _nudge = Nudge.zero;
          handles.add(
            Engraver.handleFor(LayoutRef('tempo', bar: t.bar), 'a tempo', x, y - 1.4, x + w, y + 0.4, ax, _lineTop, n),
          );
          continue;
        }
        final name = switch (t.unit) {
          NoteValue.half => 'metNoteHalfUp',
          NoteValue.eighth => 'metNote8thUp',
          _ => 'metNoteQuarterUp',
        };
        glyph(name, x, y, scale: 0.8);
        // Hals zusätzlich als Linie: im Zeichen ist er so dünn, dass er am
        // Bildschirm verschwinden kann.
        line(x + 1.268 * 0.8, y - 0.3, x + 1.268 * 0.8, y - 2.7 * 0.8, _stemT);
        var tx = x + Glyphs.get(name).right * 0.8 + 0.15;
        if (t.dotted) {
          glyph('metAugmentationDot', tx, y, scale: 0.8);
          tx += 0.5;
        }
        final bpm = t.bpm == t.bpm.roundToDouble() ? t.bpm.round().toString() : t.bpm.toStringAsFixed(1);
        final tWidth = styled('tempo', ' = $bpm', tx, y, TextRole.tempo, own: tOwn);
        _ghost = false;
        _nudge = Nudge.zero;
        handles.add(
          Engraver.handleFor(
            LayoutRef('tempo', bar: t.bar),
            '${_de ? 'Tempo' : 'Tempo'} $bpm',
            x,
            y - 2.7 * 0.8 - 0.2,
            tx + tWidth,
            y + 0.4,
            ax,
            _lineTop,
            n,
          ),
        );
      }
      // rit./accel.: Text am Anfang, gestrichelte Linie bis zum Ende (über Zeilen hinweg)
      for (final r in ramps) {
        final startHere = r.bar >= firstBar;
        final endHere = r.endBar <= lastBar;
        final x0 = startHere ? _xAt(r.bar, r.position) : _contentStart;
        final x1 = endHere ? _xAt(r.endBar, r.endPosition) : s.measures.last.x + s.measures.last.w;
        var lx = x0;
        if (startHere) {
          final w = styled('directions', r.label, x0, ty, TextRole.text, italic: true, bold: false);
          lx = x0 + w + 0.4;
        }
        if (x1 - lx > 0.8) line(lx, ty - 0.35, x1, ty - 0.35, 0.1, dash: (0.45, 0.45));
      }
    }
  }

  /// x-Stelle im Takt [bar] beim Anteil [frac] (0..1) der Taktlänge.
  double _xAt(int bar, double frac) {
    final m = s.measures.firstWhere((m) => m.index == bar, orElse: () => s.measures.last);
    final len = m.mb.length.toDouble();
    final span = BarSpan(m.index, m == s.measures.first ? _contentStart : m.x, m.x + m.w, len, [
      for (final c in m.cols) (c.onset.toDouble(), c.x + 0.6),
    ]);
    return span.xAt(frac * len) - (frac == 0 ? 0.6 : 0);
  }

  /// Strecken mit derselben Oktavierung (Anfang, Ende, Art) in dieser Zeile.
  List<(double, double, int)> _ottavaRuns({required bool above}) {
    final out = <(double, double, int)>[];
    _Ev? first, last;
    var cur = 0;
    void close() {
      if (first != null && last != null && cur != 0) {
        out.add((first!.x - 0.4, last!.x + last!.headW + 0.6, cur));
      }
      first = null;
      last = null;
    }

    for (final ev in events) {
      if (ev.voice != 0) continue;
      final o = ev.beat.ottava;
      final wanted = above ? o > 0 : o < 0;
      if (!wanted || o != cur) close();
      if (wanted) {
        cur = o;
        first ??= ev;
        last = ev;
      } else {
        cur = 0;
      }
    }
    close();
    return out;
  }

  /// „8va“ bzw. „15ma“ (oben) oder „8vb“/„15mb“ (unten) mit gestrichelter Linie und Haken am Ende.
  void _ottavaLine(double x1, double x2, double y, int o) {
    final name = switch (o) {
      2 => 'quindicesimaAlta',
      -1 => 'ottavaBassaVb',
      -2 => 'quindicesimaBassaMb',
      _ => 'ottavaAlta',
    };
    final g = Glyphs.get(name);
    const scale = 0.8;
    glyph(name, x1, y, scale: scale);
    final lx = x1 + g.right * scale + 0.3;
    final ly = y - 0.6;
    // Auch über einer einzelnen Note eine kurze Linie mit Haken
    final end = math.max(x2, lx + 1.2);
    line(lx, ly, end, ly, 0.12, dash: (0.5, 0.35));
    line(end, ly, end, o > 0 ? ly + 1.0 : ly - 1.0, 0.12);
  }

  void _voltas(double y) {
    final ms = s.measures;
    var k = 0;
    while (k < ms.length) {
      final set = ms[k].mb.endings;
      if (set.isEmpty) {
        k++;
        continue;
      }
      var j = k;
      while (j + 1 < ms.length &&
          _sameSet(ms[j + 1].mb.endings, set) &&
          !ms[j].mb.hasRepeatEnd &&
          !ms[j + 1].mb.repeatStart) {
        j++;
      }
      final startM = ms[k], endM = ms[j];
      final contFromPrev =
          k == 0 &&
          startM.index > 0 &&
          _sameSet(e.score.masterBars[startM.index - 1].endings, set) &&
          !e.score.masterBars[startM.index - 1].hasRepeatEnd;
      final contToNext =
          j == ms.length - 1 &&
          endM.index + 1 < e.score.masterBars.length &&
          _sameSet(e.score.masterBars[endM.index + 1].endings, set) &&
          !endM.mb.hasRepeatEnd;
      final x1 = (k == 0 ? _contentStart - 0.5 : startM.x) + 0.3;
      final x2 = endM.x + endM.w - 0.4;
      line(x1, y, x2, y, 0.16);
      if (!contFromPrev) {
        line(x1, y, x1, y + 1.8, 0.16);
        final sorted = set.toList()..sort();
        styled('volta', sorted.map((n) => '$n.').join(' '), x1 + 0.4, y + 1.4, TextRole.volta);
      }
      if (endM.mb.hasRepeatEnd && !contToNext) line(x2, y, x2, y + 1.8, 0.16);
      k = j + 1;
    }
  }

  bool _sameSet(Set<int> a, Set<int> b) => a.length == b.length && a.containsAll(b);

  void _directions(_Meas m, double y) {
    final start = (m == s.measures.first ? _contentStart : m.x) + 0.3;
    final end = m.x + m.w - 0.3;
    for (final d in m.mb.directions) {
      switch (d) {
        case Direction.segno || Direction.segnoSegno:
          glyph('segno', start, y + 0.2, scale: 0.7);
        case Direction.coda || Direction.doubleCoda:
          glyph('coda', start, y + 0.2, scale: 0.6);
        case Direction.fine:
          styled('directions', 'Fine', end, y, TextRole.text, align: TextAlign.right, bold: true);
        case Direction.daCapo:
          styled('directions', 'D.C.', end, y, TextRole.text, align: TextAlign.right);
        case Direction.daCapoAlFine:
          styled('directions', 'D.C. al Fine', end, y, TextRole.text, align: TextAlign.right);
        case Direction.daCapoAlCoda:
          styled('directions', 'D.C. al Coda', end, y, TextRole.text, align: TextAlign.right);
        case Direction.dalSegno:
          styled('directions', 'D.S.', end, y, TextRole.text, align: TextAlign.right);
        case Direction.dalSegnoAlFine:
          styled('directions', 'D.S. al Fine', end, y, TextRole.text, align: TextAlign.right);
        case Direction.dalSegnoAlCoda:
          styled('directions', 'D.S. al Coda', end, y, TextRole.text, align: TextAlign.right);
        case Direction.toCoda:
          styled('directions', 'To Coda', end - 2.6, y, TextRole.text, align: TextAlign.right);
          glyph('coda', end - 2.3, y + 0.2, scale: 0.6);
      }
    }
  }

  // ── Unter dem System: Dynamik, Gabeln, Liedtext ──

  void _below(double notesBottom) {
    final voice0 = events.where((ev) => ev.voice == 0).toList();
    final hasDyn = voice0.any((ev) => ev.showDynamic) || voice0.any((ev) => ev.beat.hairpin != Hairpin.none);
    var rowBottom = math.max(notesBottom, 4.0);
    // 8vb und 15mb gleich unter den Noten
    final down = _ottavaRuns(above: false);
    if (down.isNotEmpty) {
      final y = math.max(rowBottom + 2.4, 6.4);
      for (final (x1, x2, o) in down) {
        _ottavaLine(x1, x2, y, o);
      }
      rowBottom = y + 0.6;
    }
    if (hasDyn) {
      final y = rowBottom + 2.0;
      for (final ev in voice0.where((ev) => ev.showDynamic)) {
        final name = switch (ev.beat.dynamic!) {
          Dynamic.pppp => 'dynamicPPPP',
          Dynamic.ppp => 'dynamicPPP',
          Dynamic.pp => 'dynamicPP',
          Dynamic.p => 'dynamicPiano',
          Dynamic.mp => 'dynamicMP',
          Dynamic.mf => 'dynamicMF',
          Dynamic.f => 'dynamicForte',
          Dynamic.ff => 'dynamicFF',
          Dynamic.fff => 'dynamicFFF',
          Dynamic.ffff => 'dynamicFFFF',
        };
        final n = ev.beat.nudges['dynamic'] ?? Nudge.zero;
        final gx = ev.x + n.dx, gy = y + 0.4 + n.dy;
        _nudge = n;
        _hidden(ev.beat.hidden.contains('dynamic'), () => glyph(name, gx, gy));
        _nudge = Nudge.zero;
        final g = Glyphs.get(name);
        handles.add(
          Engraver.handleFor(
            _beatRef(ev, 'dynamic'),
            '${_de ? 'Dynamik' : 'Dynamic'} ${ev.beat.dynamic!.name}',
            gx,
            gy - g.top,
            gx + g.right,
            gy - g.bottom,
            ev.x,
            _lineBottom,
            n,
          ),
        );
      }
      // Gabeln: zusammenhängende Schläge mit derselben Gabel
      var k = 0;
      while (k < voice0.length) {
        final hp = voice0[k].beat.hairpin;
        if (hp == Hairpin.none) {
          k++;
          continue;
        }
        var j = k;
        while (j + 1 < voice0.length && voice0[j + 1].beat.hairpin == hp) {
          j++;
        }
        final startEv = voice0[k], endEv = voice0[j];
        var x1 = startEv.x;
        if (startEv.showDynamic) x1 += 3.6;
        final after = j + 1 < voice0.length ? voice0[j + 1].x - 0.6 : s.x1 - 0.6;
        final x2 = math.max(after, endEv.x + 1.5);
        final openStart = startEv.nextInVoice != null && k == 0 && _prevHairpin(startEv) == hp;
        final openEnd = j == voice0.length - 1 && endEv.nextInVoice?.beat.hairpin == hp;
        final hpStart = items.length;
        _ghost = startEv.beat.hidden.contains('hairpin');
        for (final l in hairpin(
          x1,
          x2,
          y,
          crescendo: hp == Hairpin.crescendo,
          openStart: openStart,
          openEnd: openEnd,
        )) {
          add(l);
        }
        _ghost = false;
        final hn = startEv.beat.nudges['hairpin'] ?? Nudge.zero;
        _nudged(
          hpStart,
          _beatRef(startEv, 'hairpin'),
          hp == Hairpin.crescendo ? 'cresc.' : 'decresc.',
          hn,
          x1,
          _lineBottom,
        );
        k = j + 1;
      }
      rowBottom = y + 1.0;
    }
    // Haltepedal: „Ped.“ beim Treten, „*“ beim Loslassen, beim Wechseln beides
    final pedals = voice0.where((ev) => ev.beat.pedal != 0).toList();
    if (pedals.isNotEmpty) {
      final y = rowBottom + 3.0;
      for (final ev in pedals) {
        final p = ev.beat.pedal;
        final px = ev.x;
        if (p >= 2) {
          glyph('keyboardPedalUp', p == 3 ? px - 1.9 : px, y, scale: 0.8);
        }
        if (p != 2) glyph('keyboardPedalPed', px, y, scale: 0.8);
      }
      rowBottom = y + 0.6;
    }
    // Liedtext
    final lyricEvs = voice0.where((ev) => ev.beat.lyrics.isNotEmpty).toList();
    if (lyricEvs.isNotEmpty) {
      final lines = lyricEvs.map((ev) => ev.beat.lyrics.length).reduce(math.max);
      for (final ev in lyricEvs) {
        final n = ev.beat.nudges['lyrics'] ?? Nudge.zero;
        final cx = ev.x + ev.headW / 2 + n.dx;
        var w = 0.0;
        var last = -1;
        _nudge = n;
        _ghost = ev.beat.hidden.contains('lyrics');
        for (var l = 0; l < lines && l < ev.beat.lyrics.length; l++) {
          final t = ev.beat.lyrics[l];
          if (t.isEmpty) continue;
          final y = rowBottom + 0.6 + e._lyricsSz * (1 + l * 1.3) + n.dy;
          w = math.max(
            w,
            styled('lyrics', t, cx, y, TextRole.lyrics, align: TextAlign.center, own: ev.beat.looks['lyrics']),
          );
          last = l;
        }
        _ghost = false;
        _nudge = Nudge.zero;
        if (last < 0) continue;
        final top = rowBottom + 0.6 + e._lyricsSz * 0.2 + n.dy;
        handles.add(
          Engraver.handleFor(
            _beatRef(ev, 'lyrics'),
            '${_de ? 'Liedtext' : 'Lyrics'} ${ev.beat.lyrics.firstWhere((t) => t.isNotEmpty, orElse: () => '')}',
            cx - w / 2,
            top,
            cx + w / 2,
            rowBottom + 0.6 + e._lyricsSz * (1.25 + last * 1.3) + n.dy,
            ev.x,
            _lineBottom,
            n,
          ),
        );
      }
    }
  }

  Hairpin? _prevHairpin(_Ev ev) {
    // Letzter Schlag der Hauptstimme vor dieser Zeile
    _Ev? prev;
    for (final m in e._measures.where((m) => m.index < firstBar).toList().reversed) {
      if (m.voices.isNotEmpty && m.voices.first.isNotEmpty) {
        prev = m.voices.first.last;
        break;
      }
    }
    return prev?.beat.hairpin;
  }

  // ── Tabulatur ──

  double _tabTop = 0;
  double _tabBottom = 0;

  double _stringY(int string) {
    final n = track.staff.stringCount;
    return _tabTop + (n - 1 - string) * e.options.tabLineSpacing;
  }

  void _tabStaff() {
    final sp = e.options.tabLineSpacing;
    final n = track.staff.stringCount;
    final voice0 = events.toList();
    final hasPm = voice0.any((ev) => ev.beat.notes.any((x) => x.palmMuted || x.letRing));
    final hasLabels = voice0.any(
      (ev) => _labels(ev, trill: e._tabOnly).isNotEmpty || (e._tabOnly && ev.beat.fade != 0),
    );
    final hasBend = voice0.any((ev) => ev.beat.notes.any((x) => x.bend != null));
    var y = e._tabOnly ? 0.0 : math.max(bottom, 4.0) + 2.2;
    final pmRows = hasPm && _techniqueTwoRows();
    if (hasPm) y += pmRows ? 2.8 : 1.4;
    if (hasLabels) y += 1.8;
    if (hasBend) y += 2.0;
    _tabTop = y;
    _tabBottom = y + (n - 1) * sp;
    for (var k = 0; k < n; k++) {
      line(s.x0, _tabTop + k * sp, s.x1, _tabTop + k * sp, _staffLineT);
    }
    for (var j = 0; j < s.measures.length; j++) {
      if (s.measures[j].simile != 0) _simileMark(s.measures[j], j, (_tabTop + _tabBottom) / 2);
    }
    // TAB-Schlüssel, auf die Höhe der Tabulatur gestreckt
    final clef = e._tabClef;
    final g = Glyphs.get(clef);
    final scale = e._tabClefScale;
    glyph(clef, s.x0 + 0.9, (_tabTop + _tabBottom) / 2 - (g.top + g.bottom) / 2 * scale, scale: scale);
    // Besondere Stimmung: Saitennamen vor der ersten Zeile
    if (s.first && !e._standardTuning) {
      for (var k = 0; k < n; k++) {
        final ly = _stringY(k);
        styled(
          'tuning',
          e._noteName(track.staff.tuning[k]),
          s.x0 - 0.5,
          ly + 0.36,
          TextRole.small,
          align: TextAlign.right,
        );
      }
    }
    // Taktlinien und Wiederholungen
    for (var j = 0; j < s.measures.length; j++) {
      final m = s.measures[j];
      if (m.mb.repeatStart) _repeatStart(j == 0 ? _contentStart - 0.2 : m.x, _tabTop, _tabBottom);
      _barline(m.x + m.w, _tabTop, _tabBottom, m, m.lastIndex == e.score.masterBars.length - 1);
      if (m.count > 1 && e._tabOnly) {
        final x0 = (j == 0 ? _contentStart : m.x + m.changeW) + 1;
        _multiRest(x0, m.x + m.w - 1, (_tabTop + _tabBottom) / 2, _tabTop - 1.6, m.count);
      }
    }
    // P.M. und let ring
    if (hasPm) _techniqueLines(_tabTop - (hasBend ? 3.2 : 1.2), twoRows: pmRows);
    // Hinweise wie A.H., S, P, rasg., w/bar und Ein-/Ausblenden in einer Reihe darüber
    if (hasLabels) {
      final ly = _tabTop - (hasBend ? 3.2 : 1.6) - (hasPm ? (pmRows ? 2.8 : 1.4) : 0);
      for (final ev in voice0) {
        final cx = ev.x + ev.headW / 2;
        final labels = _labels(ev, trill: e._tabOnly);
        if (labels.isNotEmpty) {
          final n = ev.beat.nudges['labels'] ?? Nudge.zero;
          final start = items.length;
          _hidden(ev.beat.hidden.contains('labels'), () {
            styled('technique', labels.join(' '), cx, ly, TextRole.technique, align: TextAlign.center);
          });
          _nudged(start, _beatRef(ev, 'labels'), labels.join(' '), n, cx, _tabTop);
        }
        // Ein-/Ausblenden nur hier, wenn keine Notenzeile da ist (sonst steht es über den Noten)
        if (e._tabOnly && ev.beat.fade != 0) {
          final w = labels.isEmpty ? 0.0 : e._tw('technique', labels.join(' '), TextRole.technique);
          _fadeMark(cx + (w > 0 ? w / 2 + 1.4 : 0), ly - 0.35, ev.beat.fade);
        }
      }
    }
    // Vibrato: Wellenlinie über der Tabulatur
    for (final ev in events) {
      final wide = ev.beat.notes.any((n) => n.wideVibrato);
      if (!wide && !ev.beat.notes.any((n) => n.vibrato)) continue;
      final next = ev.nextInVoice;
      final end = next != null && inSystem(next) ? next.x - 0.3 : math.min(ev.x + 3.0, s.x1 - 0.3);
      if (end > ev.x + 0.8) add(_wavy(ev.x, end, _tabTop - 0.6, wide: wide));
    }
    // Gebrochener Akkord: Pfeil-Wellenlinie links der Zahlen
    for (final ev in events) {
      if (ev.beat.arpeggio == 0) continue;
      final strs = [for (final nt in ev.beat.notes) ?nt.string];
      if (strs.isEmpty) continue;
      final ys = strs.map(_stringY);
      _arpeggioLine(ev.x - 0.5, ys.reduce(math.min) - 0.5, ys.reduce(math.max) + 0.5, ev.beat.arpeggio);
    }
    // Zahlen der Vorschlagsnoten (klein, mit Bogen zur Hauptnote)
    for (final ev in events) {
      if (ev.graces.isEmpty || ev.beat.slashed) continue;
      final start = ev.col.x - ev.col.accW + 0.25;
      for (var k = 0; k < ev.graces.length; k++) {
        final cx = start + k * _graceStep + 0.4;
        for (final nt in ev.graces[k].notes) {
          if (nt.string == null || nt.fret == null) continue;
          final ly = _stringY(nt.string!);
          final t = nt.dead ? 'x' : '${nt.fret}';
          final w = tw(t, TextRole.tab, _tabSize * 0.72);
          add(RectItem(cx - w / 2 - 0.1, ly - 0.45, w + 0.2, 0.9, background: true));
          text(t, cx, ly + _tabSize * 0.72 * 0.36, TextRole.tab, _tabSize * 0.72, align: TextAlign.center);
          if (k == ev.graces.length - 1 && ev.beat.notes.any((m) => m.string == nt.string)) {
            final x2 = ev.x + ev.headW / 2;
            if (x2 > cx + 0.8) add(arc(cx, ly - 0.65, x2, ly - 0.75, up: true, height: 0.45, thickness: 0.18));
          }
        }
      }
    }
    // Zahlen
    for (final ev in events) {
      if (ev.isRest || ev.beat.slashed) continue;
      final cx = ev.x + ev.headW / 2;
      for (final nt in ev.beat.notes) {
        if (nt.string == null || nt.fret == null) continue;
        final ly = _stringY(nt.string!);
        if (nt.tieDestination) {
          // Gehaltene Note: nur am Zeilenanfang in Klammern
          final firstInSystem = ev.tiesIn.any((t) => !inSystem(t.from));
          if (!firstInSystem) continue;
          _fret(e._fretText(nt, true), cx, ly);
          continue;
        }
        _fret(e._fretText(nt, false), cx, ly);
        // Tapping: T über der Zahl
        if (nt.tapped) text('T', cx, ly - 0.9, TextRole.technique, 0.95, align: TextAlign.center);
      }
    }
    _tabConnections();
  }

  void _fret(String t, double cx, double ly) {
    final w = tw(t, TextRole.tab, _tabSize);
    add(RectItem(cx - w / 2 - 0.15, ly - 0.55, w + 0.3, 1.1, background: true));
    text(t, cx, ly + _tabSize * 0.36, TextRole.tab, _tabSize, align: TextAlign.center);
  }

  /// Strecken mit P.M. bzw. let ring: (Beschriftung, Anfang, Ende, erster Schlag).
  List<(String, double, double, _Ev)> _techniqueRuns() {
    final evs = events.toList();
    final out = <(String, double, double, _Ev)>[];
    void runs(bool Function(_Ev) test, String label) {
      var k = 0;
      while (k < evs.length) {
        if (!test(evs[k])) {
          k++;
          continue;
        }
        var j = k;
        while (j + 1 < evs.length && test(evs[j + 1])) {
          j++;
        }
        final endEv = evs[j];
        final next = endEv.nextInVoice;
        final x2 = (next != null && inSystem(next)) ? next.x - 0.5 : endEv.x + endEv.headW + 0.8;
        out.add((label, evs[k].x, x2, evs[k]));
        k = j + 1;
      }
    }

    runs((ev) => ev.beat.notes.any((n) => n.palmMuted), 'P.M.');
    runs((ev) => ev.beat.notes.any((n) => n.letRing), 'let ring');
    return out;
  }

  /// Brauchen P.M. und let ring zwei Reihen (weil sie sich sonst berühren)?
  bool _techniqueTwoRows() {
    final runs = _techniqueRuns();
    double end((String, double, double, _Ev) r) =>
        math.max(r.$3, r.$2 + e._tw('technique', r.$1, TextRole.technique)) + 0.4;
    for (final a in runs.where((r) => r.$1 == 'P.M.')) {
      for (final b in runs.where((r) => r.$1 != 'P.M.')) {
        if (a.$2 < end(b) && b.$2 < end(a)) return true;
      }
    }
    return false;
  }

  /// P.M. und let ring mit gestrichelter Linie; let ring bei Bedarf eine Reihe höher ([twoRows]).
  /// Jede Strecke lässt sich im Layout verschieben (am ersten Schlag: 'pm' bzw. 'letring').
  void _techniqueLines(double y, {bool twoRows = false}) {
    for (final (label, x1, x2, ev) in _techniqueRuns()) {
      final key = label == 'P.M.' ? 'pm' : 'letring';
      final n = ev.beat.nudges[key] ?? Nudge.zero;
      final ly = (twoRows && label != 'P.M.' ? y - 1.4 : y) + n.dy;
      final a = x1 + n.dx, b = x2 + n.dx;
      _nudge = n;
      _ghost = ev.beat.hidden.contains(key);
      final lw = styled('technique', label, a, ly, TextRole.technique);
      if (b > a + lw + 0.6) {
        line(a + lw + 0.3, ly - 0.35, b, ly - 0.35, 0.12, dash: (0.4, 0.3));
        line(b, ly - 0.35, b, ly + 0.3, 0.12);
      }
      _ghost = false;
      _nudge = Nudge.zero;
      handles.add(
        Engraver.handleFor(
          _beatRef(ev, key),
          label,
          a,
          ly - _techniqueSize * 0.8,
          math.max(b, a + lw),
          ly + 0.35,
          ev.x,
          e._tab ? _tabTop : _lineTop,
          n,
        ),
      );
    }
  }

  void _tabConnections() {
    for (final ev in events) {
      if (ev.isRest || ev.beat.slashed) continue;
      final next = ev.nextInVoice;
      final cx = ev.x + ev.headW / 2;
      for (final n in ev.beat.notes) {
        if (n.string == null || n.fret == null) continue;
        final ly = _stringY(n.string!);
        final w = tw(e._fretText(n, false), TextRole.tab, _tabSize);
        Note? target;
        _Ev? targetEv;
        if (next != null && !next.beat.slashed) {
          for (final n2 in next.beat.notes) {
            if (n2.string == n.string) {
              target = n2;
              targetEv = next;
            }
          }
        }
        final sameSystem = targetEv != null && inSystem(targetEv);
        final cx2 = sameSystem ? targetEv.x + targetEv.headW / 2 : s.x1 + 1.0;
        final w2 = target == null ? 1.0 : tw(e._fretText(target, false), TextRole.tab, _tabSize);
        // Hammer-on / Pull-off: Bogen mit H oder P
        if (n.hammerOrigin) {
          final xa = cx, xb = sameSystem ? cx2 : s.x1 - 0.3;
          if (xb > xa + 0.5) {
            add(arc(xa, ly - 0.75, xb, ly - 0.75, up: true, height: 0.55));
            final label = (target != null && (target.fret ?? 0) < (n.fret ?? 0)) ? 'P' : 'H';
            text(label, (xa + xb) / 2, ly - 1.55, TextRole.technique, 0.95, align: TextAlign.center);
          }
        }
        // Slides
        if (n.slide & 3 != 0) {
          final upward = target != null ? (target.fret ?? 0) > (n.fret ?? 0) : true;
          final xa = cx + w / 2 + 0.2;
          final xb = sameSystem ? cx2 - w2 / 2 - 0.2 : s.x1 - 0.3;
          if (xb > xa) {
            line(xa, ly + (upward ? 0.35 : -0.35), xb, ly + (upward ? -0.35 : 0.35), 0.13);
          }
        }
        if (n.slide & 4 != 0) line(cx + w / 2 + 0.2, ly - 0.3, cx + w / 2 + 1.7, ly + 0.6, 0.13);
        if (n.slide & 8 != 0) line(cx + w / 2 + 0.2, ly + 0.3, cx + w / 2 + 1.7, ly - 0.6, 0.13);
        if (n.slide & 16 != 0) line(cx - w / 2 - 1.7, ly + 0.6, cx - w / 2 - 0.2, ly - 0.3, 0.13);
        if (n.slide & 32 != 0) line(cx - w / 2 - 1.7, ly - 0.6, cx - w / 2 - 0.2, ly + 0.3, 0.13);
        // Saitenziehen
        final b = n.bend;
        if (b != null && b.maxSemitones > 0) {
          final bendStart = items.length;
          _hidden(ev.beat.hidden.contains('bend'), () => _bendCurve(b, cx, w, ly, _tabTop - 1.6));
          // Alle Bendings eines Schlags zusammen verschiebbar
          final bn = ev.beat.nudges['bend'] ?? Nudge.zero;
          _nudged(bendStart, _beatRef(ev, 'bend'), _bendLabel(b.maxSemitones), bn, cx, ly);
        }
      }
    }
  }

  /// Bending als Folge von Pfeilen nach seiner Kurve (`Bend.steps`): hinauf mit der Stufe darüber,
  /// hinunter (Loslassen) zurück; die Höhe jeder Spitze nach ihrer Stufe (die höchste bei [topY]).
  /// Beginnt es schon gezogen, steht zuerst ein senkrechter Pfeil über der Zahl.
  void _bendCurve(Bend b, double cx, double w, double ly, double topY) {
    final steps = b.steps;
    final max = b.maxSemitones;
    if (steps.isEmpty || max <= 0) return;
    final base = ly - 0.7;
    double yOf(double s) => s <= 0.01 ? base : base - (base - topY) * (s / max);
    var x = cx + w / 2 + 0.1;
    var y = ly - 0.2;
    var cur = steps.first;
    if (cur > 0.01) {
      final ty = yOf(cur);
      line(cx, ly - 0.6, cx, ty + 0.5, 0.13);
      add(PathItem([0, cx, ty, 1, cx - 0.3, ty + 0.6, 1, cx + 0.3, ty + 0.6, 4]));
      text(_bendLabel(cur), cx, ty - 0.4, TextRole.technique, 1.0, align: TextAlign.center);
      x = cx + 0.3;
      y = ty + 0.2;
    }
    for (var i = 1; i < steps.length; i++) {
      final s = steps[i];
      final up = s > cur;
      final ty = yOf(s);
      final x2 = x + (up ? 1.4 : 1.2);
      for (final it in bendArrow(x, y, x2, ty)) {
        add(it);
      }
      if (up) text(_bendLabel(s), x2, ty - 0.4, TextRole.technique, 1.0, align: TextAlign.center);
      x = x2 + 0.1;
      y = up ? ty + 0.2 : ty;
      cur = s;
    }
  }

  String _bendLabel(double semitones) {
    final tones = semitones / 2;
    if ((tones - 1).abs() < 0.01) return 'full';
    final whole = tones.floor();
    final rest = tones - whole;
    final frac = rest < 0.13
        ? ''
        : rest < 0.38
        ? '¼'
        : rest < 0.63
        ? '½'
        : '¾';
    if (whole == 0) return frac;
    return '$whole$frac';
  }
}
