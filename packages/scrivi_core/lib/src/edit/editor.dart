import 'dart:convert';
import 'dart:math' as math;

import '../io/scrivi_format.dart';
import '../model/fraction.dart';
import '../model/pitch.dart';
import '../model/chord_library.dart';
import '../model/score.dart';
import '../model/text_look.dart';
import '../render/display.dart' show LayoutRef;
import 'patterns.dart';

/// Stelle, an der geschrieben wird: Takt, Schlag (in Stimme 1) und Saite.
class EditCursor {
  const EditCursor({this.bar = 0, this.beat = 0, this.string = 0});
  final int bar;
  final int beat;

  /// Saite (0 = tiefste) für die Eingabe in der Tabulatur.
  final int string;

  EditCursor copyWith({int? bar, int? beat, int? string}) =>
      EditCursor(bar: bar ?? this.bar, beat: beat ?? this.beat, string: string ?? this.string);

  bool before(EditCursor o) => bar < o.bar || (bar == o.bar && beat < o.beat);

  @override
  bool operator ==(Object other) =>
      other is EditCursor && other.bar == bar && other.beat == beat && other.string == string;

  @override
  int get hashCode => Object.hash(bar, beat, string);
}

/// Spieltechniken zum Ein- und Ausschalten.
enum Technique {
  palmMute,
  letRing,
  dead,
  ghost,
  vibrato,
  harmonic,
  hammer,
  slide,
  bend,
  bendHalf,
  accent,
  staccato,
  tenuto,
  marcato,
  tapping,
  shiftSlide,
  slideInBelow,
  slideInAbove,
  slideOutDown,
  slideOutUp,
  wideVibrato,
  artificialHarmonic,
  pinchHarmonic,
  slap,
  pop,
  trill,
  stringNumber,
}

/// Bearbeitet ein Stück: Cursor, Eingabe, Takte, Rückgängig.
///
/// Geschrieben wird im Überschreib-Modus: Ein Ton ersetzt, was an seiner Stelle
/// stand; was übrig bleibt, wird mit Pausen gefüllt. So ist jeder Takt immer
/// genau voll. Geschrieben wird in Stimme 1 der gewählten Spur.
///
/// Rückgängig: Vor jeder Änderung wird das ganze Stück als Text gemerkt
/// (wie es in der Datei steht). Einfach und sicher, auch bei grossen Änderungen.
class ScoreEditor {
  ScoreEditor(Score score, {this.track = 0}) : _score = score {
    _clampCursor();
  }

  Score _score;
  Score get score => _score;

  /// Spur, in der geschrieben wird.
  int track;

  EditCursor cursor = const EditCursor();

  /// Anfang der Auswahl (null = keine Auswahl).
  EditCursor? anchor;

  /// Notenwert für neue Töne.
  NoteDuration duration = const NoteDuration(NoteValue.quarter);

  /// Zählt jede Änderung am Stück (für Speichern und Neusetzen).
  int revision = 0;

  final _undo = <String>[];
  final _redo = <String>[];
  static const _maxUndo = 200;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  Track get _track => _score.tracks[track];
  bool get stringed => _track.staff.isStringed;

  /// Schlagzeug-Spur (Instrumente statt Tonhöhen).
  bool get percussion => _track.percussion;

  /// Schlagzeug: Instrument [key] (General-MIDI-Taste, z. B. 36 Bassdrum, 38 Snare, 42 Hi-Hat) am Cursor.
  /// Auf einer Pause wird geschrieben (Notenwert wie gewählt), zu einem Schlag kommt es dazu,
  /// ist es dort schon, wird es entfernt. Der Cursor bleibt, damit man stapeln kann.
  void inputDrum(int key) {
    if (!_track.percussion) return;
    final b = currentBeat;
    if (b == null) return;
    _begin();
    final note = Note(pitch: Pitch.fromMidi(key));
    final beats = beatsOf(cursor.bar);
    if (b.isRest) {
      _writeNotes([note]);
    } else if (b.notes.any((n) => n.pitch.midi == key)) {
      beats[cursor.beat] = b.copyWith(
        notes: [
          for (final n in b.notes)
            if (n.pitch.midi != key) n,
        ],
      );
    } else {
      beats[cursor.beat] = b.copyWith(notes: [...b.notes, note]);
    }
    _done();
  }

  /// Steht das Schlagzeug-Instrument [key] am Cursor?
  bool hasDrum(int key) => currentBeat?.notes.any((n) => n.pitch.midi == key) ?? false;

  // ───────────────────────── Rückgängig ─────────────────────────

  String _snapshot() => jsonEncode(ScriviFormat.toJson(_score));

  Score _restore(String s) => ScriviFormat.fromJson(jsonDecode(s) as Map<String, dynamic>);

  /// Vor jeder Änderung aufrufen.
  void _begin() {
    _undo.add(_snapshot());
    if (_undo.length > _maxUndo) _undo.removeAt(0);
    _redo.clear();
  }

  void _done() {
    _normalize();
    _keepSimiles();
    _pruneVoices();
    _clampCursor();
    revision++;
  }

  bool undo() {
    if (_undo.isEmpty) return false;
    _redo.add(_snapshot());
    _score = _restore(_undo.removeLast());
    _clampCursor();
    revision++;
    return true;
  }

  bool redo() {
    if (_redo.isEmpty) return false;
    _undo.add(_snapshot());
    _score = _restore(_redo.removeLast());
    _clampCursor();
    revision++;
    return true;
  }

  // ───────────────────────── Hilfen ─────────────────────────

  Fraction barLength(int bar) => _score.masterBars[bar].length;

  /// Stimme, in die geschrieben wird (0 = Stimme 1 … 3 = Stimme 4).
  int voice = 0;

  static const maxVoices = 4;

  /// In Stimme [v] schreiben; der Cursor bleibt an derselben Stelle im Takt.
  void setVoice(int v) {
    final nv = v.clamp(0, maxVoices - 1).toInt();
    if (nv == voice) return;
    final at = cursorOnset.toDouble();
    voice = nv;
    _pruneVoices();
    setCursor(cursor.bar, at, select: false);
    revision++;
  }

  /// Schläge der gewählten Stimme im Takt [bar] (bei Bedarf mit Pausen angelegt).
  List<Beat> beatsOf(int bar) {
    final b = _track.bars[bar];
    while (b.voices.length <= voice) {
      b.voices.add(Voice(_rests(barLength(bar))));
    }
    final v = b.voices[voice].beats;
    if (v.isEmpty) v.addAll(_rests(barLength(bar)));
    return v;
  }

  /// Leere Zusatzstimmen (nur Pausen) am Ende weglassen, damit keine überflüssigen Pausen erscheinen.
  void _pruneVoices() {
    for (final t in _score.tracks) {
      for (final bar in t.bars) {
        while (bar.voices.length > 1 && bar.voices.last.beats.every((b) => b.isRest && b.text == null)) {
          bar.voices.removeLast();
        }
      }
    }
  }

  /// Schlag unter dem Cursor (null, wenn der Takt leer ist).
  Beat? get currentBeat {
    final beats = beatsOf(cursor.bar);
    return cursor.beat < beats.length ? beats[cursor.beat] : null;
  }

  /// Beginn eines Schlags im Takt (ganze Noten).
  Fraction onsetOf(int bar, int beat) {
    var t = Fraction.zero;
    final beats = beatsOf(bar);
    for (var i = 0; i < beat && i < beats.length; i++) {
      if (beats[i].grace == GraceType.none) t = t + beats[i].duration.length;
    }
    return t;
  }

  /// Beginn des Schlags unter dem Cursor.
  Fraction get cursorOnset => onsetOf(cursor.bar, cursor.beat);

  /// Pausen, die zusammen [length] ergeben (möglichst wenige, auch punktiert).
  static List<Beat> _rests(Fraction length) => [for (final d in durationsFor(length)) Beat(duration: d)];

  /// Pausen ab der Stelle [start] im Takt: zuerst bis zum nächsten Schlag
  /// auffüllen, dann grössere Werte (so wie man Pausen liest).
  static List<Beat> _restsAt(Fraction start, Fraction length) {
    final out = <Beat>[];
    var t = start;
    final end = start + length;
    var guard = 0;
    bool on(Fraction pos, Fraction grid) => (pos / grid).d == 1;
    while (t < end && guard++ < 64) {
      NoteDuration? best;
      for (final v in NoteValue.values) {
        final plain = NoteDuration(v);
        if (plain.length <= end - t && on(t, plain.length) && (best == null || plain.length > best.length)) {
          best = plain;
        }
        final dotted = NoteDuration(v, dots: 1);
        if (dotted.length <= end - t && on(t, v.length.scale(2)) && (best == null || dotted.length > best.length)) {
          best = dotted;
        }
      }
      if (best == null) {
        out.addAll(_rests(end - t));
        break;
      }
      out.add(Beat(duration: best));
      t = t + best.length;
    }
    return out;
  }

  /// Notenwerte, die zusammen [length] ergeben (grösste zuerst).
  static List<NoteDuration> durationsFor(Fraction length) {
    final out = <NoteDuration>[];
    var rest = length;
    var guard = 0;
    while (rest > Fraction.zero && guard++ < 64) {
      NoteDuration? best;
      for (final v in NoteValue.values) {
        for (final dots in const [1, 0]) {
          final d = NoteDuration(v, dots: dots);
          if (d.length <= rest && (best == null || d.length > best.length)) best = d;
        }
      }
      if (best == null) break;
      out.add(best);
      rest = rest - best.length;
    }
    return out;
  }

  /// Grösster Notenwert, der in [space] passt (für zu lange Töne am Taktende).
  static NoteDuration _fit(NoteDuration want, Fraction space) {
    if (want.length <= space) return want;
    final ds = durationsFor(space);
    return ds.isEmpty ? want : ds.first;
  }

  /// Schläge von [from] bis [to] (ganze Noten) durch [insert] ersetzen. Ein
  /// Schlag, der über [to] hinausreicht, wird durch Pausen ergänzt. [from] muss
  /// ein Schlaganfang sein. Gibt den Index des ersten eingefügten Schlags zurück.
  int _replace(int bar, Fraction from, Fraction to, List<Beat> insert) {
    final beats = beatsOf(bar);
    var t = Fraction.zero;
    var first = -1;
    var last = -1;
    var end = Fraction.zero;
    for (var i = 0; i < beats.length; i++) {
      final b = beats[i];
      if (b.grace != GraceType.none) continue;
      final e = t + b.duration.length;
      if (t >= from && t < to) {
        if (first < 0) first = i;
        last = i;
        end = e;
      }
      t = e;
    }
    if (first < 0) {
      // Nichts zu ersetzen (Takt zu kurz): hinten anfügen
      beats.addAll(insert);
      return beats.length - insert.length;
    }
    // Vorschläge vor dem ersten ersetzten Schlag bleiben, die dazwischen gehen mit.
    beats.removeRange(first, last + 1);
    final fill = end > to ? _restsAt(to, end - to) : const <Beat>[];
    beats.insertAll(first, [...insert, ...fill]);
    return first;
  }

  void _clampCursor() {
    final n = _score.masterBars.length;
    final bar = cursor.bar.clamp(0, math.max(0, n - 1)).toInt();
    if (n == 0) {
      cursor = const EditCursor();
      return;
    }
    final beats = beatsOf(bar);
    final beat = cursor.beat.clamp(0, math.max(0, beats.length - 1)).toInt();
    final strings = math.max(1, _track.staff.stringCount);
    cursor = EditCursor(bar: bar, beat: beat, string: cursor.string.clamp(0, strings - 1).toInt());
    final a = anchor;
    if (a != null) {
      final ab = a.bar.clamp(0, n - 1).toInt();
      anchor = a.copyWith(bar: ab, beat: a.beat.clamp(0, math.max(0, beatsOf(ab).length - 1)));
    }
  }

  // ───────────────────────── Cursor ─────────────────────────

  /// Einen Schlag weiter (bzw. zurück); am Ende des Stücks kommt ein neuer Takt dazu.
  void moveBeat(int dir, {bool select = false}) {
    _selecting(select);
    var bar = cursor.bar, beat = cursor.beat + dir;
    if (beat >= beatsOf(bar).length) {
      if (bar + 1 >= _score.masterBars.length) {
        if (select) return;
        _begin();
        _insertBarsRaw(bar + 1, 1);
        _done();
      }
      bar++;
      beat = 0;
    } else if (beat < 0) {
      if (bar == 0) return;
      bar--;
      beat = beatsOf(bar).length - 1;
    }
    cursor = cursor.copyWith(bar: bar, beat: beat);
  }

  void moveBar(int dir, {bool select = false}) {
    _selecting(select);
    final bar = (cursor.bar + dir).clamp(0, _score.masterBars.length - 1);
    cursor = cursor.copyWith(bar: bar, beat: 0);
  }

  /// Saite wechseln: +1 = höhere Saite.
  void moveString(int dir) {
    if (!stringed) return;
    cursor = cursor.copyWith(string: (cursor.string + dir).clamp(0, _track.staff.stringCount - 1));
  }

  /// Cursor auf Takt [bar], an den Schlag, der die Stelle [position] (ganze Noten) enthält.
  void setCursor(int bar, double position, {int? string, bool select = false}) {
    _selecting(select);
    final beats = beatsOf(bar);
    var t = 0.0, best = 0;
    for (var i = 0; i < beats.length; i++) {
      if (beats[i].grace != GraceType.none) continue;
      final len = beats[i].duration.length.toDouble();
      if (position >= t - 1e-9) best = i;
      t += len;
      if (position < t) break;
    }
    cursor = EditCursor(bar: bar, beat: best, string: string ?? cursor.string);
    _clampCursor();
  }

  void _selecting(bool select) {
    if (select) {
      anchor ??= cursor;
    } else {
      anchor = null;
    }
  }

  /// Ausgewählter Bereich (Anfang, Ende), beide einschliesslich, oder null.
  (EditCursor, EditCursor)? get selection {
    final a = anchor;
    if (a == null) return null;
    return a.before(cursor) ? (a, cursor) : (cursor, a);
  }

  void selectAll() {
    anchor = const EditCursor();
    final last = _score.masterBars.length - 1;
    cursor = cursor.copyWith(bar: last, beat: beatsOf(last).length - 1);
  }

  /// Alle Schläge (Takt, Index) im Bereich, von vorne nach hinten.
  Iterable<(int, int)> _range((EditCursor, EditCursor) r) sync* {
    final (a, b) = r;
    for (var bar = a.bar; bar <= b.bar; bar++) {
      final n = beatsOf(bar).length;
      final from = bar == a.bar ? a.beat : 0;
      final to = bar == b.bar ? b.beat : n - 1;
      for (var i = from; i <= to && i < n; i++) {
        yield (bar, i);
      }
    }
  }

  /// Schläge, auf die sich ein Befehl bezieht: die Auswahl oder der Schlag unter dem Cursor.
  List<(int, int)> get _targets {
    final s = selection;
    return s == null ? [(cursor.bar, cursor.beat)] : _range(s).toList();
  }

  // ───────────────────────── Tonhöhen ─────────────────────────

  /// Ansicht „transponiert“: so viele Halbtöne zeigt die App die Spur
  /// zusätzlich höher (Instrument in B: 2). Eingaben werden zurückgerechnet.
  int viewShift = 0;

  /// Tonart, wie sie in der Ansicht erscheint.
  KeySignature _viewKey(int bar) => _score.masterBars[bar].key.transposed(viewShift);

  /// Klingende Tonhöhe aus der geschriebenen (wie sie in der Ansicht steht).
  Pitch _concert(Pitch written) {
    if (viewShift != 0) {
      return written.transposedBy(
        -_track.transposeSemitones - viewShift,
        fifths: _score.masterBars[cursor.bar].key.fifths,
      );
    }
    final t = _track.transposeSemitones;
    if (t % 12 == 0) return written.octaves(-t ~/ 12);
    return Pitch.fromMidi(written.midi - t, fifths: _score.masterBars[cursor.bar].key.fifths);
  }

  Pitch _writtenFor(Pitch concert, int fifths) {
    final t = _track.transposeSemitones;
    if (t % 12 == 0) return concert.octaves(t ~/ 12);
    return Pitch.fromMidi(concert.midi + t, fifths: fifths);
  }

  /// Saite und Bund für eine klingende Tonhöhe: möglichst nahe beim zuletzt
  /// gespielten Bund, sonst so tief wie möglich (bis Bund 12).
  (int, int)? _place(int midi, {int? preferString, int? nearFret, Set<int> taken = const {}}) {
    final st = _track.staff;
    if (!st.isStringed) return null;
    if (preferString != null && !taken.contains(preferString)) {
      // Die gewünschte Saite nur, wenn der Bund bequem liegt (nahe beim vorigen bzw. bis Bund 12)
      final f = midi - st.tuning[preferString] - st.capo;
      final comfortable = nearFret != null ? (f - nearFret).abs() <= 4 : f <= 12;
      if (f >= 0 && f <= st.fretCount && comfortable) return (preferString, f);
    }
    (int, int)? best;
    var bestScore = double.infinity;
    for (var s = 0; s < st.stringCount; s++) {
      if (taken.contains(s)) continue;
      final f = midi - st.tuning[s] - st.capo;
      if (f < 0 || f > st.fretCount) continue;
      final score = nearFret != null ? (f - nearFret).abs() + (f == 0 ? 0.5 : 0) : f + (f > 12 ? 20 : 0);
      if (score < bestScore) {
        bestScore = score.toDouble();
        best = (s, f);
      }
    }
    return best;
  }

  /// Letzter Ton vor dem Cursor (für Oktave und Lage).
  Note? _previousNote() {
    for (var bar = cursor.bar; bar >= 0; bar--) {
      final beats = beatsOf(bar);
      final from = bar == cursor.bar ? math.min(cursor.beat, beats.length) - 1 : beats.length - 1;
      for (var i = from; i >= 0; i--) {
        final n = beats[i].notes;
        if (n.isNotEmpty) return n.last;
      }
    }
    return null;
  }

  Note _noteForWritten(Pitch written, {int? string, Set<int> taken = const {}}) {
    final concert = _concert(written);
    final prev = _previousNote();
    final place = _place(concert.midi, preferString: string, nearFret: prev?.fret, taken: taken);
    return Note(pitch: concert, written: _stored(written, concert), string: place?.$1, fret: place?.$2);
  }

  Note _noteForFret(int string, int fret) {
    final st = _track.staff;
    final midi = st.tuning[string] + st.capo + fret;
    final fifths = _score.masterBars[cursor.bar].key.fifths;
    final concert = Pitch.fromMidi(midi, fifths: fifths);
    final written = _writtenFor(concert, fifths);
    return Note(pitch: concert, written: written == concert ? null : written, string: string, fret: fret);
  }

  // ───────────────────────── Eingabe ─────────────────────────

  /// Am Cursor einen Schlag mit [notes] schreiben (Notenwert: [duration]).
  void _writeNotes(List<Note> notes) {
    final bar = cursor.bar;
    if (graceNext) {
      // Vorschlagsnote vor den Schlag am Cursor; der Schlag selbst bleibt
      graceNext = false;
      beatsOf(bar).insert(
        cursor.beat,
        Beat(duration: const NoteDuration(NoteValue.eighth), notes: notes, grace: GraceType.beforeBeat),
      );
      cursor = cursor.copyWith(beat: cursor.beat + 1);
      return;
    }
    final from = cursorOnset;
    final old = currentBeat;
    // In einer n-tole bleibt der Wert: die Note kommt in den freien Platz der Gruppe
    if (old != null && old.duration.tuplet != null && old.grace == GraceType.none) {
      beatsOf(bar)[cursor.beat] = old.copyWith(notes: notes);
      return;
    }
    final d = _fit(duration, barLength(bar) - from);
    final beat = Beat(duration: d, notes: notes, chordId: old?.chordId, text: old?.text, lyrics: old?.lyrics);
    final i = _replace(bar, from, from + d.length, [beat]);
    cursor = cursor.copyWith(beat: i);
  }

  /// Mikrofon: der gehörte (klingende) Ton [midi] mit dem gewählten Notenwert
  /// an den Cursor, Saite und Bund bequem nahe beim vorigen Ton; danach zum
  /// nächsten Schlag (am Ende kommt ein Takt dazu).
  void inputHeard(int midi) {
    if (_track.percussion || midi < 0 || midi > 127) return;
    final fifths = _score.masterBars[cursor.bar].key.fifths;
    inputPitch(Pitch.fromMidi(midi, fifths: fifths < 0 ? -1 : 1));
  }

  /// Eine Note mit genau dieser Schreibweise (klingend) am Cursor schreiben, Saite und Bund nahe beim
  /// vorigen Bund, dann einen Schlag weiter (z. B. Tonleitern für Arbeitsblätter).
  /// Mehrere Töne zugleich (MIDI-Keyboard): als Akkord am Cursor, jeder Ton auf einer eigenen Saite
  /// nahe beim vorigen Bund, dann einen Schlag weiter. Beim Schlagzeug: die Instrumente dieser Tasten.
  void inputHeardChord(List<int> midis) {
    final list = midis.where((m) => m >= 0 && m <= 127).toSet().toList()..sort();
    if (list.isEmpty) return;
    if (_track.percussion) {
      for (final k in list) {
        if (!hasDrum(k)) inputDrum(k);
      }
      moveBeat(1);
      return;
    }
    if (list.length == 1) return inputHeard(list.first);
    final fifths = _score.masterBars[cursor.bar].key.fifths;
    _begin();
    final taken = <int>{};
    var near = _previousNote()?.fret;
    final notes = <Note>[];
    for (final m in list) {
      final place = _place(m, nearFret: near, taken: taken);
      if (place != null) {
        taken.add(place.$1);
        near ??= place.$2;
      }
      notes.add(
        Note(
          pitch: Pitch.fromMidi(m, fifths: fifths < 0 ? -1 : 1),
          string: place?.$1,
          fret: place?.$2,
        ),
      );
    }
    _writeNotes(notes);
    _done();
    moveBeat(1);
  }

  /// [string]/[fret]: Saite und Bund vorgeben (sonst sucht Scrivi selbst).
  void inputPitch(Pitch concert, {int? string, int? fret}) {
    final midi = concert.midi;
    if (_track.percussion || midi < 0 || midi > 127) return;
    _begin();
    final place = string != null && fret != null ? (string, fret) : _place(midi, nearFret: _previousNote()?.fret);
    _writeNotes([Note(pitch: concert, string: place?.$1, fret: place?.$2)]);
    final placed = currentBeat?.notes.last.string;
    if (placed != null) cursor = cursor.copyWith(string: placed);
    _done();
    moveBeat(1);
  }

  // ───────────────────────── Vorzeichen, Vorschläge ─────────────────────────

  /// Die nächste eingegebene Note wird eine Vorschlagsnote vor dem Schlag am Cursor.
  bool graceNext = false;

  /// Hat der Schlag am Cursor Vorschlagsnoten vor sich?
  bool get hasGraceBefore {
    final beats = beatsOf(cursor.bar);
    return cursor.beat > 0 && cursor.beat <= beats.length && beats[cursor.beat - 1].grace != GraceType.none;
  }

  /// Vorschlag: steht schon einer vor dem Schlag, wird er entfernt; sonst wird
  /// die nächste Note ein Vorschlag.
  void toggleGrace() {
    if (hasGraceBefore) {
      _begin();
      final beats = beatsOf(cursor.bar);
      var i = cursor.beat;
      while (i > 0 && beats[i - 1].grace != GraceType.none) {
        beats.removeAt(i - 1);
        i--;
      }
      cursor = cursor.copyWith(beat: i);
      graceNext = false;
      _done();
      return;
    }
    graceNext = !graceNext;
  }

  /// Töne, die ein Befehl am Cursor betrifft: auf einer Saite nur deren Ton, sonst alle.
  bool Function(Note) _hitAt(Beat b) {
    final onString = selection == null && stringed && b.notes.any((n) => n.string == cursor.string);
    return (n) => !onString || n.string == cursor.string;
  }

  /// Vorzeichen setzen: −2 𝄫, −1 ♭, 0 ♮, 1 ♯, 2 𝄪 auf dem geschriebenen Stammton
  /// (die Note bleibt auf ihrer Linie, ihr Klang ändert sich).
  void setAccidental(int alter) {
    final targets = _targets;
    _begin();
    var changed = false;
    for (final (bar, i) in targets) {
      final beats = beatsOf(bar);
      final b = beats[i];
      if (b.isRest || _track.percussion) continue;
      final hit = _hitAt(b);
      beats[i] = b.copyWith(
        notes: [
          for (final n in b.notes)
            if (hit(n)) _withAccidental(n, alter, bar) else n,
        ],
      );
      changed = true;
    }
    if (!changed) {
      _undo.removeLast();
      return;
    }
    _done();
  }

  /// Geschriebene Tonhöhe zum Speichern: immer in der klingenden Ansicht (ohne
  /// Instrument-Transposition), nur wenn sie von der klingenden abweicht.
  Pitch? _stored(Pitch viewWritten, Pitch concert) {
    if (viewShift == 0) return viewWritten == concert ? null : viewWritten;
    final t = _track.transposeSemitones;
    if (t == 0) return null;
    return t % 12 == 0 ? concert.octaves(t ~/ 12) : null;
  }

  Note _withAccidental(Note n, int alter, int bar) {
    var shown = n.shownFor(_track.transposeSemitones);
    if (viewShift != 0) shown = shown.transposedBy(viewShift, fifths: _score.masterBars[bar].key.fifths);
    final written = Pitch(shown.step, alter, shown.octave);
    final concert = _concert(written);
    if (concert.midi == n.pitch.midi && shown == written) return n;
    var string = n.string, fret = n.fret;
    final st = _track.staff;
    if (st.isStringed && string != null) {
      final f = concert.midi - st.tuning[string] - st.capo;
      if (f >= 0 && f <= st.fretCount) {
        fret = f;
      } else {
        final place = _place(concert.midi, nearFret: n.fret);
        string = place?.$1;
        fret = place?.$2;
      }
    }
    final w = _stored(written, concert);
    return n.copyWith(pitch: concert, written: w, clearWritten: w == null, string: string, fret: fret);
  }

  /// Vorzeichen zur Erinnerung (in Klammern) ein/aus.
  void toggleCourtesy() {
    final targets = _targets;
    _begin();
    var changed = false;
    for (final (bar, i) in targets) {
      final beats = beatsOf(bar);
      final b = beats[i];
      if (b.isRest) continue;
      final hit = _hitAt(b);
      final on = !b.notes.where(hit).first.courtesy;
      beats[i] = b.copyWith(notes: [for (final n in b.notes) hit(n) ? n.copyWith(courtesy: on) : n]);
      changed = true;
    }
    if (!changed) {
      _undo.removeLast();
      return;
    }
    _done();
  }

  /// Oktavierung (8va = 1, 15ma = 2, 8vb = −1, 15mb = −2) für die Auswahl bzw.
  /// den Schlag am Cursor; ist sie schon gesetzt, wird sie entfernt.
  void setOttava(int o) {
    final targets = _targets;
    if (targets.isEmpty) return;
    final all = targets.every((t) => beatsOf(t.$1)[t.$2].ottava == o);
    _begin();
    for (final (bar, i) in targets) {
      final beats = beatsOf(bar);
      beats[i] = beats[i].copyWith(ottava: all ? 0 : o);
    }
    _done();
  }

  /// Eigenschaft der Schläge in der Auswahl bzw. am Cursor ändern (ein Rückgängig-Schritt).
  void _changeBeats(Beat Function(Beat b) change, {bool notesOnly = true}) {
    final targets = _targets;
    _begin();
    var changed = false;
    for (final (bar, i) in targets) {
      final beats = beatsOf(bar);
      if (notesOnly && beats[i].isRest) continue;
      beats[i] = change(beats[i]);
      changed = true;
    }
    if (!changed) {
      _undo.removeLast();
      return;
    }
    _done();
  }

  /// Wert einer Schlag-Eigenschaft: gesetzt, wenn alle Ziele ihn schon haben, sonst [value] (dann 0).
  bool _allBeats(bool Function(Beat b) test) => _targets.every((t) => test(beatsOf(t.$1)[t.$2]));

  /// Tremolo-Picking (schnell wiederholt, Zweiunddreissigstel) ein/aus.
  void toggleTremolo() {
    final off = _allBeats((b) => b.tremolo > 0);
    _changeBeats((b) => b.copyWith(tremolo: off ? 0 : 3));
  }

  /// Akkord brechen: 1 aufwärts, −1 abwärts (nochmals = aus).
  void setArpeggio(int dir) {
    final off = _allBeats((b) => b.arpeggio == dir);
    _changeBeats((b) => b.copyWith(arpeggio: off ? 0 : dir));
  }

  void toggleRasgueado() {
    final off = _allBeats((b) => b.rasgueado);
    _changeBeats((b) => b.copyWith(rasgueado: !off));
  }

  /// Einblenden (1), Ausblenden (2), Anschwellen (3); nochmals = aus.
  void setFade(int fade) {
    final off = _allBeats((b) => b.fade == fade);
    _changeBeats((b) => b.copyWith(fade: off ? 0 : fade));
  }

  /// Tremolo-Hebel: kurz [semitones] hinunter und zurück (negativ); nochmals = aus.
  void setWhammy(int semitones) {
    final off = _allBeats((b) => b.whammy == semitones);
    _changeBeats((b) => b.copyWith(whammy: off ? 0 : semitones));
  }

  /// Haltepedal: 1 treten, 2 loslassen, 3 wechseln (nochmals = aus). Auch auf Pausen.
  void setPedal(int pedal) {
    final off = _allBeats((b) => b.pedal == pedal);
    _changeBeats((b) => b.copyWith(pedal: off ? 0 : pedal), notesOnly: false);
  }

  /// Oktavierung am Cursor (für die Eingabe im Notensystem).
  int get _ottavaHere => currentBeat?.ottava ?? 0;

  // ───────────────────────── Form: Häuser, Sprünge, Wiederholungszeichen ─────────────────────────

  /// Häuser (1., 2. …) für die ausgewählten Takte bzw. den Takt am Cursor.
  void setEndings(Set<int> endings) {
    final s = selection;
    final from = s?.$1.bar ?? cursor.bar, to = s?.$2.bar ?? cursor.bar;
    _begin();
    for (var b = from; b <= to; b++) {
      _score.masterBars[b] = _score.masterBars[b].copyWith(endings: {...endings});
    }
    _done();
  }

  /// Alle Sprungzeichen am Takt des Cursors auf einmal (ein Rückgängig-Schritt).
  void setDirections(Set<Direction> directions) {
    _begin();
    _score.masterBars[cursor.bar] = _score.masterBars[cursor.bar].copyWith(directions: {...directions});
    _done();
  }

  /// Sprungzeichen (Segno, Coda, D.C. …) am Takt des Cursors ein/aus.
  void toggleDirection(Direction d) {
    final mb = _score.masterBars[cursor.bar];
    final set = {...mb.directions};
    if (!set.remove(d)) set.add(d);
    _begin();
    _score.masterBars[cursor.bar] = mb.copyWith(directions: set);
    _done();
  }

  /// Wiederholungszeichen im Takt am Cursor: 1 = wie der Takt davor, 2 = wie
  /// die zwei Takte davor (belegt diesen und den nächsten Takt), 0 = aus.
  /// Die Noten werden mitkopiert, damit das Abspielen stimmt.
  void setSimile(int n) {
    final t = _track;
    final b = cursor.bar;
    final count = n == 2 ? 2 : 1;
    if (n != 0) {
      if (b - count < 0 || b + count - 1 >= _score.masterBars.length) return;
      for (var k = 0; k < count; k++) {
        if (barLength(b + k) != barLength(b - count + k)) return;
      }
    }
    _begin();
    if (n == 0) {
      final cur = t.bars[b].simile;
      final start = cur == 3 ? b - 1 : b;
      final len = cur == 2 || cur == 3 ? 2 : 1;
      for (var k = 0; k < len && start + k < t.bars.length; k++) {
        t.bars[start + k] = _withSimile(t.bars[start + k], 0);
      }
    } else {
      for (var k = 0; k < count; k++) {
        final src = ScriviFormat.barFromJson(ScriviFormat.barToJson(t.bars[b - count + k]));
        t.bars[b + k] = Bar(clef: t.bars[b + k].clef, voices: src.voices, simile: n == 1 ? 1 : (k == 0 ? 2 : 3));
      }
    }
    _simileEdit = false;
    _done();
  }

  static Bar _withSimile(Bar b, int s) => Bar(clef: b.clef, voices: b.voices, simile: s);

  /// Nach jeder Änderung: Wiederholungszeichen folgen ihrer Vorlage. Wurde im
  /// Takt mit dem Zeichen selbst etwas geändert, gilt das Zeichen nicht mehr.
  bool _simileEdit = true;

  void _keepSimiles() {
    final editHere = _simileEdit;
    _simileEdit = true;
    for (final t in _score.tracks) {
      for (var b = 0; b < t.bars.length; b++) {
        final s = t.bars[b].simile;
        if (s == 0 || s == 3) continue;
        final len = s == 2 ? 2 : 1;
        if (b - len < 0 || b + len - 1 >= t.bars.length) {
          t.bars[b] = _withSimile(t.bars[b], 0);
          continue;
        }
        var same = true;
        for (var k = 0; k < len; k++) {
          final a = jsonEncode(ScriviFormat.barToJson(_withSimile(t.bars[b + k], 0)));
          final src = jsonEncode(ScriviFormat.barToJson(_withSimile(t.bars[b - len + k], 0)));
          if (a != src) same = false;
        }
        if (same) continue;
        final touched = editHere && identical(t, _track) && cursor.bar >= b && cursor.bar < b + len;
        for (var k = 0; k < len; k++) {
          if (touched) {
            t.bars[b + k] = _withSimile(t.bars[b + k], 0);
          } else {
            final src = ScriviFormat.barFromJson(ScriviFormat.barToJson(t.bars[b - len + k]));
            t.bars[b + k] = Bar(clef: t.bars[b + k].clef, voices: src.voices, simile: t.bars[b + k].simile);
          }
        }
      }
    }
  }

  /// Bundzahl auf der Saite des Cursors. Ist am Cursor schon ein Ton, kommt
  /// die Saite dazu (Akkord); sonst entsteht ein neuer Ton.
  void inputFret(int fret) {
    if (!stringed) return;
    final st = _track.staff;
    if (fret < 0 || fret > st.fretCount) return;
    _begin();
    final note = _noteForFret(cursor.string, fret);
    final b = currentBeat;
    if (b != null && !b.isRest && !b.slashed) {
      final notes = [
        for (final n in b.notes)
          if (n.string != cursor.string) n,
        note,
      ]..sort((x, y) => (x.string ?? 0).compareTo(y.string ?? 0));
      beatsOf(cursor.bar)[cursor.beat] = b.copyWith(notes: notes);
    } else {
      _writeNotes([note]);
    }
    _done();
  }

  /// Notenname (Stammton 0 = C … 6 = H). Die Oktave ist die nächste zum vorigen
  /// Ton, das Vorzeichen kommt aus der Tonart. [addToChord]: zum Akkord hinzufügen.
  void inputStep(int step, {bool addToChord = false}) {
    if (_track.percussion) return;
    _begin();
    final key = _viewKey(cursor.bar);
    final alter = key.alterFor(step);
    final prev = _previousNote();
    final shown = prev?.shownFor(_track.transposeSemitones);
    final ref = shown == null
        ? _middleOfStaff()
        : (viewShift == 0 ? shown : shown.transposedBy(viewShift, fifths: key.fifths));
    // Oktave so wählen, dass der Abstand zum vorigen Ton höchstens eine Quarte ist
    var best = Pitch(step, alter, ref.octave);
    for (final o in [ref.octave - 1, ref.octave, ref.octave + 1]) {
      final p = Pitch(step, alter, o);
      if ((p.diatonic - ref.diatonic).abs() < (best.diatonic - ref.diatonic).abs()) best = p;
    }
    _inputWritten(best, addToChord);
    _done();
  }

  /// Note an einer Stelle im Notensystem (mit dem Stift angetippt): geschriebener
  /// Stammton seit C0 gezählt, Vorzeichen aus der Tonart.
  void inputDiatonic(int diatonic, {bool addToChord = false}) {
    if (_track.percussion) return;
    _begin();
    // Unter einer 8va-Linie steht die Note tiefer, als sie gemeint ist
    final d = diatonic + 7 * _ottavaHere;
    final step = d % 7;
    final alter = _viewKey(cursor.bar).alterFor(step);
    _inputWritten(Pitch(step, alter, d ~/ 7), addToChord);
    _done();
  }

  /// Stift: Note an der Stelle [diatonic] (geschriebener Stammton seit C0, wie
  /// in der Ansicht). Auf einer Pause wird sie geschrieben, auf einem Schlag mit
  /// Noten kommt sie zum Akkord dazu; steht dort schon eine Note, bleibt alles,
  /// wie es ist (nur der Cursor). Gibt zurück, ob sich etwas geändert hat.
  bool penNote(int diatonic) {
    final b = currentBeat;
    if (_track.percussion || b == null) return false;
    if (!b.isRest && b.notes.any((n) => _viewDiatonic(n, cursor.bar) == diatonic)) return false;
    inputDiatonic(diatonic, addToChord: !b.isRest);
    return true;
  }

  /// Geschriebene Lage einer Note in der Ansicht (Stammton seit C0).
  int _viewDiatonic(Note n, int bar) {
    var p = n.shownFor(_track.transposeSemitones);
    if (viewShift != 0) p = p.transposedBy(viewShift, fifths: _score.masterBars[bar].key.fifths);
    return p.diatonic - 7 * _ottavaHere;
  }

  /// Klaviatur: Taste [midi], wie sie in der Ansicht geschrieben steht (Schreibweise nach der
  /// Tonart). [addToChord]: zum Akkord am Cursor dazu. Der Cursor bleibt (wie bei A–G).
  void inputKey(int midi, {bool addToChord = false}) {
    if (_track.percussion || midi < 0 || midi > 127) return;
    _begin();
    final key = _viewKey(cursor.bar);
    Pitch? spelled;
    for (var step = 0; step < 7; step++) {
      final p = Pitch(step, key.alterFor(step), 4);
      if ((p.midi - midi) % 12 == 0) spelled = Pitch.fromMidiSpelled(midi, step, p.alter);
    }
    var p = spelled ?? Pitch.fromMidi(midi, fifths: key.fifths);
    // Unter einer 8va-Linie gilt die Taste als geschrieben, klingt also höher
    if (_ottavaHere != 0) p = p.octaves(_ottavaHere);
    _inputWritten(p, addToChord);
    _done();
  }

  /// Tonhöhe einer Note, wie sie in der Ansicht geschrieben steht (für die Klaviatur;
  /// [ottava] des Schlags: unter 8va steht sie eine Oktave tiefer).
  int viewMidi(Note n, int bar, {int ottava = 0}) {
    var p = n.shownFor(_track.transposeSemitones);
    if (viewShift != 0) p = p.transposedBy(viewShift, fifths: _score.masterBars[bar].key.fifths);
    return p.midi - 12 * ottava;
  }

  void _inputWritten(Pitch best, bool addToChord) {
    final b = currentBeat;
    if (addToChord && b != null && !b.isRest) {
      final taken = {for (final n in b.notes) ?n.string};
      final note = _noteForWritten(best, taken: taken);
      beatsOf(cursor.bar)[cursor.beat] = b.copyWith(notes: [...b.notes, note]);
    } else {
      _writeNotes([_noteForWritten(best, string: stringed ? cursor.string : null)]);
    }
    final placed = currentBeat?.notes.last.string;
    if (placed != null) cursor = cursor.copyWith(string: placed);
  }

  Pitch _middleOfStaff() => switch (_track.bars[cursor.bar].clef) {
    Clef.bass => const Pitch(1, 0, 3),
    Clef.alto => const Pitch(0, 0, 4),
    Clef.tenor => const Pitch(5, 0, 3),
    _ => const Pitch(6, 0, 4),
  };

  /// Pause am Cursor bzw. alle ausgewählten Schläge zu Pausen machen.
  void toRest() {
    _begin();
    for (final (bar, i) in _targets) {
      final beats = beatsOf(bar);
      final b = beats[i];
      if (stringed && selection == null && b.notes.length > 1 && b.notes.any((n) => n.string == cursor.string)) {
        // Nur den Ton auf der Saite des Cursors entfernen
        beats[i] = b.copyWith(
          notes: [
            for (final n in b.notes)
              if (n.string != cursor.string) n,
          ],
        );
      } else {
        beats[i] = Beat(duration: b.duration, chordId: b.chordId, text: b.text, lyrics: b.lyrics);
      }
    }
    _done();
  }

  /// Notenwert für die Eingabe; ändert auch den Schlag unter dem Cursor.
  void setDuration(NoteValue v) {
    duration = NoteDuration(v, dots: duration.dots, tuplet: duration.tuplet);
    _changeCurrentDuration(NoteDuration(v, dots: currentBeat?.duration.dots ?? 0));
  }

  /// Punkt ein/aus (Eingabe und Schlag unter dem Cursor).
  /// Doppelpunkt (der Wert wird um drei Viertel länger).
  void toggleDoubleDot() {
    final b = currentBeat;
    final dots = (b?.duration.dots ?? duration.dots) == 2 ? 0 : 2;
    duration = NoteDuration(duration.value, dots: dots);
    if (b != null) _changeCurrentDuration(NoteDuration(b.duration.value, dots: dots));
  }

  void toggleDot() {
    final b = currentBeat;
    final dots = (b?.duration.dots ?? duration.dots) > 0 ? 0 : 1;
    duration = NoteDuration(duration.value, dots: dots);
    if (b != null) _changeCurrentDuration(NoteDuration(b.duration.value, dots: dots));
  }

  /// Notenwert des Schlags unter dem Cursor ändern (überschreibt, was folgt).
  void _changeCurrentDuration(NoteDuration d) {
    final b = currentBeat;
    if (b == null || b.duration.tuplet != null) return;
    final bar = cursor.bar;
    final from = cursorOnset;
    final nd = _fit(d, barLength(bar) - from);
    if (nd.length == b.duration.length && nd.value == b.duration.value) return;
    _begin();
    final oldEnd = from + b.duration.length;
    final newEnd = from + nd.length;
    final i = _replace(bar, from, newEnd > oldEnd ? newEnd : oldEnd, [
      b.copyWith(duration: nd),
      if (newEnd < oldEnd) ..._restsAt(newEnd, oldEnd - newEnd),
    ]);
    cursor = cursor.copyWith(beat: i);
    _done();
  }

  /// Triole ein/aus: Aus einem Schlag werden drei Triolen-Werte im Raum von zwei.
  void toggleTriplet() => toggleTuplet(3);

  /// n-tole ab dem Schlag am Cursor (3 → Triole, 5 → Quintole …): [actual]
  /// Noten in der Zeit von 2, 4 bzw. 8 normalen. Steht schon eine n-tole da,
  /// wird sie wieder aufgelöst.
  void toggleTuplet(int actual) {
    final b = currentBeat;
    if (b == null || actual < 2) return;
    final bar = cursor.bar;
    final beats = beatsOf(bar);
    _begin();
    if (b.duration.tuplet == null) {
      final normal = actual <= 3 ? 2 : (actual < 8 ? 4 : 8);
      final v = b.duration.value;
      final from = cursorOnset;
      final span = v.length.scale(normal);
      if (from + span > barLength(bar)) {
        _undo.removeLast();
        return;
      }
      final t = Tuplet(actual, normal);
      final i = _replace(bar, from, from + span, [
        b.copyWith(duration: NoteDuration(v, tuplet: t)),
        for (var k = 1; k < actual; k++) Beat(duration: NoteDuration(v, tuplet: t)),
      ]);
      cursor = cursor.copyWith(beat: i);
    } else {
      // Ganze Gruppe finden und durch normale Werte ersetzen
      final v = b.duration.value;
      final normal = b.duration.tuplet!.normal;
      final group = v.length.scale(normal);
      var start = cursor.beat;
      var t = cursorOnset;
      // Gruppe beginnt dort, wo die Zeit ab Taktanfang ein Vielfaches der Gruppenlänge ist
      while (start > 0 && beats[start - 1].duration.tuplet != null) {
        final probe = t - beats[start - 1].duration.length;
        final ratio = probe / group;
        start--;
        t = probe;
        if (ratio.toDouble() == ratio.toDouble().roundToDouble()) break;
      }
      final first = beats[start];
      final i = _replace(bar, t, t + group, [
        Beat(duration: NoteDuration(v), notes: first.notes, chordId: first.chordId, text: first.text),
        for (var k = 1; k < normal; k++) Beat(duration: NoteDuration(v)),
      ]);
      cursor = cursor.copyWith(beat: i);
    }
    _done();
  }

  /// Haltebogen vom vorigen Schlag: Die Töne werden übernommen und gebunden.
  void toggleTie() {
    final b = currentBeat;
    if (b == null) return;
    _begin();
    final beats = beatsOf(cursor.bar);
    if (b.notes.isNotEmpty && b.notes.every((n) => n.tieDestination)) {
      beats[cursor.beat] = b.copyWith(notes: [for (final n in b.notes) n.copyWith(tieDestination: false)]);
    } else {
      final prev = _previousBeat(cursor.bar, cursor.beat);
      if (prev == null || prev.isRest) {
        _undo.removeLast();
        return;
      }
      beats[cursor.beat] = b.copyWith(
        notes: [
          for (final n in prev.notes)
            n.copyWith(tieDestination: true, tieOrigin: false, hammerOrigin: false, hammerDestination: false, slide: 0),
        ],
      );
    }
    _done();
  }

  Beat? _previousBeat(int bar, int beat) {
    if (beat > 0) return beatsOf(bar)[beat - 1];
    if (bar == 0) return null;
    final b = beatsOf(bar - 1);
    return b.isEmpty ? null : b.last;
  }

  /// Halbtöne höher/tiefer (Auswahl oder Schlag unter dem Cursor).
  void transposeSelection(int semitones) {
    _begin();
    for (final (bar, i) in _targets) {
      final beats = beatsOf(bar);
      final b = beats[i];
      if (b.isRest) continue;
      final fifths = _score.masterBars[bar].key.fifths;
      beats[i] = b.copyWith(notes: [for (final n in b.notes) _shift(n, semitones, fifths)]);
    }
    _done();
  }

  Note _shift(Note n, int semitones, int fifths) {
    final concert = Pitch.fromMidi(
      n.pitch.midi + semitones,
      fifths: fifths < 0 || semitones < 0 && fifths == 0 ? -1 : 1,
    );
    final written = _writtenFor(concert, fifths);
    var out = n.copyWith(pitch: concert, written: written, clearWritten: written == concert);
    if (n.string != null && stringed) {
      final place = _place(concert.midi, preferString: n.string);
      out = place == null ? out : out.copyWith(string: place.$1, fret: place.$2);
    }
    return out;
  }

  /// Technik an den Tönen am Cursor ein/aus (in der Tab: nur die Saite des Cursors, falls dort ein Ton ist).
  void toggleTechnique(Technique t) {
    final targets = _targets;
    _begin();
    var changed = false;
    for (final (bar, i) in targets) {
      final beats = beatsOf(bar);
      final b = beats[i];
      if (b.isRest) continue;
      final onString = selection == null && stringed && b.notes.any((n) => n.string == cursor.string);
      bool hit(Note n) => !onString || n.string == cursor.string;
      final sample = b.notes.firstWhere(hit);
      final on = !_has(sample, t);
      beats[i] = b.copyWith(notes: [for (final n in b.notes) hit(n) ? _set(n, t, on) : n]);
      changed = true;
    }
    if (!changed) {
      _undo.removeLast();
      return;
    }
    _done();
  }

  static bool _has(Note n, Technique t) => switch (t) {
    Technique.palmMute => n.palmMuted,
    Technique.letRing => n.letRing,
    Technique.dead => n.dead,
    Technique.ghost => n.ghost,
    Technique.vibrato => n.vibrato,
    Technique.harmonic => n.harmonic && n.harmonicType == 0,
    Technique.hammer => n.hammerOrigin,
    Technique.slide => n.slide & 2 != 0,
    Technique.bend => n.bend != null && (n.bend!.maxSemitones - 2).abs() < 0.01,
    Technique.bendHalf => n.bend != null && (n.bend!.maxSemitones - 1).abs() < 0.01,
    Technique.accent => n.accent & 8 != 0,
    Technique.staccato => n.accent & 1 != 0,
    Technique.tenuto => n.accent & 16 != 0,
    Technique.marcato => n.accent & 4 != 0,
    Technique.tapping => n.tapped,
    Technique.shiftSlide => n.slide & 1 != 0,
    Technique.slideInBelow => n.slide & 16 != 0,
    Technique.slideInAbove => n.slide & 32 != 0,
    Technique.slideOutDown => n.slide & 4 != 0,
    Technique.slideOutUp => n.slide & 8 != 0,
    Technique.wideVibrato => n.wideVibrato,
    Technique.artificialHarmonic => n.harmonic && n.harmonicType == 1,
    Technique.pinchHarmonic => n.harmonic && n.harmonicType == 2,
    Technique.slap => n.slap,
    Technique.pop => n.pop,
    Technique.trill => n.trill != 0,
    Technique.stringNumber => n.stringNumber,
  };

  /// Slide-Art setzen: die Bits einer Gruppe (zum nächsten Ton, hinein, hinaus) schliessen sich aus.
  static Note _slide(Note n, int bit, bool on) {
    final group = bit <= 2 ? 3 : (bit <= 8 ? 12 : 48);
    return n.copyWith(slide: on ? (n.slide & ~group) | bit : n.slide & ~bit);
  }

  static Note _set(Note n, Technique t, bool on) => switch (t) {
    Technique.palmMute => n.copyWith(palmMuted: on),
    Technique.letRing => n.copyWith(letRing: on),
    Technique.dead => n.copyWith(dead: on),
    Technique.ghost => n.copyWith(ghost: on),
    Technique.vibrato => n.copyWith(vibrato: on),
    Technique.harmonic => n.copyWith(harmonic: on, harmonicType: 0),
    Technique.hammer => n.copyWith(hammerOrigin: on),
    Technique.slide => _slide(n, 2, on),
    Technique.shiftSlide => _slide(n, 1, on),
    Technique.slideInBelow => _slide(n, 16, on),
    Technique.slideInAbove => _slide(n, 32, on),
    Technique.slideOutDown => _slide(n, 4, on),
    Technique.slideOutUp => _slide(n, 8, on),
    Technique.wideVibrato => n.copyWith(wideVibrato: on, vibrato: on ? false : n.vibrato),
    Technique.artificialHarmonic => n.copyWith(harmonic: on, harmonicType: on ? 1 : 0),
    Technique.pinchHarmonic => n.copyWith(harmonic: on, harmonicType: on ? 2 : 0),
    Technique.slap => n.copyWith(slap: on, pop: on ? false : n.pop),
    Technique.pop => n.copyWith(pop: on, slap: on ? false : n.slap),
    Technique.trill => n.copyWith(trill: on ? 2 : 0),
    Technique.stringNumber => n.copyWith(stringNumber: on),
    Technique.bend =>
      on
          ? n.copyWith(bend: const Bend([BendPoint(0, 0), BendPoint(0.5, 2), BendPoint(1, 2)]))
          : n.copyWith(clearBend: true),
    Technique.bendHalf =>
      on
          ? n.copyWith(bend: const Bend([BendPoint(0, 0), BendPoint(0.5, 1), BendPoint(1, 1)]))
          : n.copyWith(clearBend: true),
    Technique.accent => n.copyWith(accent: on ? n.accent | 8 : n.accent & ~8),
    Technique.staccato => n.copyWith(accent: on ? n.accent | 1 : n.accent & ~1),
    Technique.tenuto => n.copyWith(accent: on ? n.accent | 16 : n.accent & ~16),
    Technique.marcato => n.copyWith(accent: on ? n.accent | 4 : n.accent & ~4),
    Technique.tapping => n.copyWith(tapped: on),
  };

  /// Fingersatz an den Tönen am Cursor (in der Tab: nur die Saite des Cursors): [left] Greifhand
  /// 1–4/5 = Daumen, [right] Anschlagshand 1 p … 5 c. Derselbe Wert nochmals = entfernen.
  void setFinger({int? left, int? right}) {
    final targets = _targets;
    _begin();
    var changed = false;
    for (final (bar, i) in targets) {
      final beats = beatsOf(bar);
      final b = beats[i];
      if (b.isRest) continue;
      final onString = selection == null && stringed && b.notes.any((n) => n.string == cursor.string);
      bool hit(Note n) => !onString || n.string == cursor.string;
      final sample = b.notes.firstWhere(hit);
      final off = left != null ? sample.leftFinger == left : sample.rightFinger == right;
      beats[i] = b.copyWith(
        notes: [
          for (final n in b.notes)
            !hit(n)
                ? n
                : left != null
                ? n.copyWith(leftFinger: off ? 0 : left)
                : n.copyWith(rightFinger: off ? 0 : right),
        ],
      );
      changed = true;
    }
    if (!changed) {
      _undo.removeLast();
      return;
    }
    _done();
  }

  /// Fingersatz des Tons am Cursor (Greifhand bzw. Anschlagshand), 0 = keiner.
  int fingerAtCursor({bool left = true}) {
    final b = currentBeat;
    if (b == null || b.isRest) return 0;
    final n = b.notes.where((n) => !stringed || n.string == cursor.string).firstOrNull ?? b.notes.first;
    return left ? n.leftFinger : n.rightFinger;
  }

  /// Gilt die Technik für den Ton am Cursor? (für die Anzeige der Knöpfe)
  bool hasTechnique(Technique t) {
    final b = currentBeat;
    if (b == null || b.isRest) return false;
    final n = b.notes.where((n) => !stringed || n.string == cursor.string).firstOrNull ?? b.notes.first;
    return _has(n, t);
  }

  // ───────────────────────── Akkorde, Text, Liedtext ─────────────────────────

  /// Akkordsymbol am Cursor setzen (leer = entfernen).
  void setChord(String name) {
    final b = currentBeat;
    if (b == null) return;
    _begin();
    final n = name.trim();
    final beats = beatsOf(cursor.bar);
    if (n.isEmpty) {
      beats[cursor.beat] = b.copyWith(clearChord: true);
    } else {
      final chords = _track.chords;
      var id = chords.entries.where((e) => e.value.name == n).map((e) => e.key).firstOrNull;
      if (id == null) {
        id = chords.isEmpty ? 0 : chords.keys.reduce(math.max) + 1;
        chords[id] = ChordDef(name: n);
      }
      beats[cursor.beat] = b.copyWith(chordId: id);
    }
    _done();
  }

  /// Griffbild, wie es der Notensatz für den Akkord [name] der Spur [track] zeigt (von Hand bearbeitet,
  /// aus der Datei oder aus der eingebauten Sammlung); null = keines.
  ChordDiagram? diagramOf(int track, String name) {
    final t = _score.tracks[track];
    final def = t.chords.values.where((c) => c.name == name).firstOrNull;
    final d = def?.diagram;
    if (d != null && d.stringCount == t.staff.stringCount && d.visible && (d.played >= 3 || d.edited)) return d;
    if (t.staff.capo != 0) return null;
    return ChordLibrary.lookup(name, t.staff.tuning);
  }

  /// Griffbild für alle Akkorde [name] der Spur [track] setzen (null = wieder wie gerechnet).
  void setChordDiagram(int track, String name, ChordDiagram? diagram) {
    final chords = _score.tracks[track].chords;
    final ids = [
      for (final e in chords.entries)
        if (e.value.name == name) e.key,
    ];
    if (ids.isEmpty) return;
    _begin();
    for (final id in ids) {
      chords[id] = ChordDef(name: name, diagram: diagram);
    }
    _done();
  }

  String chordAtCursor() {
    final id = currentBeat?.chordId;
    return id == null ? '' : (_track.chords[id]?.name ?? '');
  }

  /// Text über dem Schlag (leer = entfernen).
  void setText(String text) {
    final b = currentBeat;
    if (b == null) return;
    _begin();
    final t = text.trim();
    beatsOf(cursor.bar)[cursor.beat] = t.isEmpty ? b.copyWith(clearText: true) : b.copyWith(text: t);
    _done();
  }

  /// Liedtext-Silbe (Strophe [line]) am Cursor.
  void setLyric(String syllable, {int line = 0}) {
    final b = currentBeat;
    if (b == null) return;
    _begin();
    final lyrics = [...b.lyrics];
    while (lyrics.length <= line) {
      lyrics.add('');
    }
    lyrics[line] = syllable.trim();
    while (lyrics.isNotEmpty && lyrics.last.isEmpty) {
      lyrics.removeLast();
    }
    beatsOf(cursor.bar)[cursor.beat] = b.copyWith(lyrics: lyrics);
    _done();
  }

  /// Zum nächsten Schlag mit Ton (für die Liedtext-Eingabe).
  void nextNote() {
    var bar = cursor.bar, beat = cursor.beat + 1;
    while (bar < _score.masterBars.length) {
      final beats = beatsOf(bar);
      for (var i = beat; i < beats.length; i++) {
        if (!beats[i].isRest && !beats[i].notes.every((n) => n.tieDestination)) {
          cursor = cursor.copyWith(bar: bar, beat: i);
          anchor = null;
          return;
        }
      }
      bar++;
      beat = 0;
    }
  }

  /// Dynamik am Schlag des Cursors (null = entfernen).
  void setDynamic(Dynamic? d) {
    final b = currentBeat;
    if (b == null) return;
    _begin();
    beatsOf(cursor.bar)[cursor.beat] = d == null ? b.copyWith(clearDynamic: true) : b.copyWith(dynamic: d);
    _done();
  }

  /// Gabel (cresc./decresc.) für die Auswahl bzw. den Schlag am Cursor; gleiche Gabel = ausschalten.
  void toggleHairpin(Hairpin h) {
    final targets = _targets;
    if (targets.isEmpty) return;
    _begin();
    final (b0, i0) = targets.first;
    final off = beatsOf(b0)[i0].hairpin == h;
    for (final (bar, i) in targets) {
      final beats = beatsOf(bar);
      beats[i] = beats[i].copyWith(hairpin: off ? Hairpin.none : h);
    }
    _done();
  }

  /// Schläge der Stimme ab ([bar], [i]) einschliesslich, über die Takte hinweg.
  Iterable<(int, int)> _beatsFrom(int bar, int i) sync* {
    for (var b = bar; b < _score.masterBars.length; b++) {
      final n = beatsOf(b).length;
      for (var k = b == bar ? i : 0; k < n; k++) {
        yield (b, k);
      }
    }
  }

  /// Bindebogen über die Auswahl (von der ersten bis zur letzten Note); ohne Auswahl von der Note
  /// am Cursor zur nächsten. Steht genau dieser Bogen schon da (bzw. beginnt am Cursor einer), wird
  /// er entfernt.
  void toggleSlur() {
    final b = currentBeat;
    if (selection == null && b != null && b.slur & 1 != 0) {
      _begin();
      for (final (bar, i) in _beatsFrom(cursor.bar, cursor.beat)) {
        final beats = beatsOf(bar);
        final first = bar == cursor.bar && i == cursor.beat;
        if (first) {
          beats[i] = beats[i].copyWith(slur: beats[i].slur & ~1);
        } else if (beats[i].slur & 2 != 0) {
          beats[i] = beats[i].copyWith(slur: beats[i].slur & ~2);
          break;
        }
      }
      _done();
      return;
    }
    List<(int, int)> span;
    if (selection == null) {
      if (b == null || b.isRest) return;
      final next = _beatsFrom(cursor.bar, cursor.beat).skip(1).where((t) => !beatsOf(t.$1)[t.$2].isRest);
      if (next.isEmpty) return;
      span = [(cursor.bar, cursor.beat), next.first];
    } else {
      span = _targets.where((t) => !beatsOf(t.$1)[t.$2].isRest).toList();
    }
    if (span.length < 2) return;
    Beat at((int, int) t) => beatsOf(t.$1)[t.$2];
    final already =
        at(span.first).slur & 1 != 0 &&
        at(span.last).slur & 2 != 0 &&
        span.skip(1).take(span.length - 2).every((t) => at(t).slur == 0);
    _begin();
    // Zwischen Anfang und Ende kein anderer Bogen; ein Bogen, der am Anfang endet bzw. am Ende beginnt, bleibt
    final (b0, i0) = span.first;
    final (b1, i1) = span.last;
    for (final (bar, i) in _range((EditCursor(bar: b0, beat: i0), EditCursor(bar: b1, beat: i1)))) {
      final beats = beatsOf(bar);
      final isFirst = bar == b0 && i == i0, isLast = bar == b1 && i == i1;
      var s = isFirst ? beats[i].slur & 2 : (isLast ? beats[i].slur & 1 : 0);
      if (!already && isFirst) s |= 1;
      if (!already && isLast) s |= 2;
      beats[i] = beats[i].copyWith(slur: s);
    }
    _done();
  }

  /// Anschlag: 1 = abwärts, −1 = aufwärts, gleicher Wert = ausschalten.
  void togglePickStroke(int dir) {
    final b = currentBeat;
    if (b == null) return;
    _begin();
    beatsOf(cursor.bar)[cursor.beat] = b.copyWith(pickStroke: b.pickStroke == dir ? 0 : dir);
    _done();
  }

  void toggleFermata() {
    final b = currentBeat;
    if (b == null) return;
    _begin();
    beatsOf(cursor.bar)[cursor.beat] = b.copyWith(fermata: !b.fermata);
    _done();
  }

  // ───────────────────────── Takte ─────────────────────────

  void _insertBarsRaw(int at, int count) {
    final ref = _score.masterBars[(at - 1).clamp(0, _score.masterBars.length - 1)];
    for (var k = 0; k < count; k++) {
      _score.masterBars.insert(at, MasterBar(time: ref.time, key: ref.key, swing: ref.swing));
      for (final t in _score.tracks) {
        final clef = t.bars.isEmpty ? Clef.treble : t.bars[(at - 1).clamp(0, t.bars.length - 1)].clef;
        t.bars.insert(at, Bar(clef: clef, voices: [Voice(_rests(ref.time.length))]));
      }
    }
    for (var i = 0; i < _score.tempos.length; i++) {
      final m = _score.tempos[i];
      if (m.bar >= at && !(m.bar == 0 && at == 0)) _score.tempos[i] = _tempoAt(m, m.bar + count);
    }
    _shiftRampsInsert(at, count);
    _dropLayoutHints();
  }

  static TempoMark _tempoAt(TempoMark m, int bar) => TempoMark(
    bar: bar,
    position: m.position,
    bpm: m.bpm,
    unit: m.unit,
    dotted: m.dotted,
    visible: m.visible,
    aTempo: m.aTempo,
  );

  /// rit./accel. nach dem Einfügen von [count] Takten bei [at] nachführen.
  void _shiftRampsInsert(int at, int count) {
    for (var i = 0; i < _score.ramps.length; i++) {
      final r = _score.ramps[i];
      _score.ramps[i] = r.copyWith(
        bar: r.bar >= at && !(r.bar == 0 && at == 0) ? r.bar + count : r.bar,
        endBar: r.endBar >= at ? r.endBar + count : r.endBar,
      );
    }
  }

  /// rit./accel. nach dem Löschen der Takte [from]..[to] nachführen (ganz gelöschte fallen weg).
  void _shiftRampsRemove(int from, int to) {
    final count = to - from + 1;
    final out = <TempoRamp>[];
    for (final r in _score.ramps) {
      var bar = r.bar, pos = r.position, end = r.endBar, endPos = r.endPosition;
      if (bar >= from && bar <= to) {
        bar = from;
        pos = 0;
      } else if (bar > to) {
        bar -= count;
      }
      if (end >= from && end <= to) {
        end = from - 1;
        endPos = 1;
      } else if (end > to) {
        end -= count;
      }
      if (end < bar || bar >= _score.masterBars.length || end < 0) continue;
      out.add(r.copyWith(bar: bar, position: pos, endBar: end, endPosition: endPos));
    }
    _score.ramps
      ..clear()
      ..addAll(out);
  }

  /// Die Zeilenaufteilung aus der Datei passt nach Taktänderungen nicht mehr.
  void _dropLayoutHints() {
    for (var i = 0; i < _score.tracks.length; i++) {
      final t = _score.tracks[i];
      if (t.layoutHint == null) continue;
      _score.tracks[i] = Track(
        name: t.name,
        shortName: t.shortName,
        staff: t.staff,
        bars: t.bars,
        chords: t.chords,
        transposeSemitones: t.transposeSemitones,
        program: t.program,
        instrumentKey: t.instrumentKey,
        mix: t.mix,
      );
    }
  }

  /// [count] leere Takte vor (bzw. nach) dem Takt am Cursor einfügen.
  void insertBars({bool after = true, int count = 1}) {
    _begin();
    final at = after ? cursor.bar + 1 : cursor.bar;
    _insertBarsRaw(at, count);
    cursor = EditCursor(bar: at, beat: 0, string: cursor.string);
    anchor = null;
    _done();
  }

  /// Takte der Auswahl (bzw. den Takt am Cursor) löschen. Mindestens ein Takt bleibt.
  void deleteBars() {
    final s = selection;
    final from = s?.$1.bar ?? cursor.bar, to = s?.$2.bar ?? cursor.bar;
    final n = _score.masterBars.length;
    if (to - from + 1 >= n) {
      // Alles löschen hiesse: ein leerer Takt bleibt
      _begin();
      for (var b = 0; b < n; b++) {
        for (final t in _score.tracks) {
          t.bars[b] = Bar(clef: t.bars[b].clef, voices: [Voice(_rests(barLength(b)))]);
        }
      }
      _removeBars(1, n - 1);
      cursor = EditCursor(string: cursor.string);
      anchor = null;
      _done();
      return;
    }
    _begin();
    _removeBars(from, to);
    cursor = EditCursor(bar: math.min(from, _score.masterBars.length - 1), string: cursor.string);
    anchor = null;
    _done();
  }

  void _removeBars(int from, int to) {
    final count = to - from + 1;
    if (count <= 0) return;
    _score.masterBars.removeRange(from, to + 1);
    for (final t in _score.tracks) {
      if (from < t.bars.length) t.bars.removeRange(from, math.min(to + 1, t.bars.length));
    }
    final tempos = <TempoMark>[];
    for (final m in _score.tempos) {
      if (m.bar < from) {
        tempos.add(m);
      } else if (m.bar > to) {
        tempos.add(_tempoAt(m, m.bar - count));
      } else if (m.bar == from) {
        // Tempo im gelöschten Bereich gilt ab der Stelle weiter
        tempos.add(_tempoAt(m, math.min(from, _score.masterBars.length - 1)));
      }
    }
    _score.tempos
      ..clear()
      ..addAll(tempos);
    _shiftRampsRemove(from, to);
    _dropLayoutHints();
  }

  /// Taktart ab dem Takt am Cursor (bis zum nächsten Wechsel).
  void setTimeSignature(TimeSignature ts) {
    _begin();
    final start = cursor.bar;
    final old = _score.masterBars[start].time;
    for (var b = start; b < _score.masterBars.length; b++) {
      final mb = _score.masterBars[b];
      if (b > start && mb.time != old) break;
      final keep = mb.partial != null && mb.partial! < ts.length;
      _score.masterBars[b] = mb.copyWith(time: ts, clearPartial: !keep);
      for (final t in _score.tracks) {
        if (b < t.bars.length) _refit(t.bars[b], _score.masterBars[b].length);
      }
    }
    _done();
  }

  /// Inhalt eines Takts an eine neue Länge anpassen: kürzen bzw. mit Pausen füllen.
  static void _refit(Bar bar, Fraction length) {
    for (final v in bar.voices) {
      var t = Fraction.zero;
      final out = <Beat>[];
      for (final b in v.beats) {
        if (b.grace != GraceType.none) {
          out.add(b);
          continue;
        }
        if (t >= length) break;
        final room = length - t;
        if (b.duration.length <= room) {
          out.add(b);
          t = t + b.duration.length;
        } else {
          final d = _fit(b.duration, room);
          out.add(b.copyWith(duration: d));
          t = t + d.length;
        }
      }
      if (t < length) out.addAll(_restsAt(t, length - t));
      v.beats
        ..clear()
        ..addAll(out);
    }
  }

  /// Schlüssel der Spur am Cursor ändern, ab dem Takt am Cursor bis zum nächsten Wechsel
  /// (mit [toEnd] bis zum Schluss). Die Töne bleiben, nur ihr Platz im Notensystem ändert sich.
  void setClef(Clef clef, {bool toEnd = false}) {
    final t = _track;
    final start = cursor.bar;
    if (start >= t.bars.length || t.percussion || clef == Clef.neutral) return;
    final old = t.bars[start].clef;
    if (old == clef && !toEnd) return;
    _begin();
    for (var b = start; b < t.bars.length; b++) {
      final bar = t.bars[b];
      if (b > start && !toEnd && bar.clef != old) break;
      t.bars[b] = Bar(clef: clef, voices: bar.voices, simile: bar.simile);
    }
    _done();
  }

  /// Schlüssel der Spur am Cursor.
  Clef get clefAtCursor => cursor.bar < _track.bars.length ? _track.bars[cursor.bar].clef : Clef.treble;

  /// Auftakt bzw. kürzerer Takt am Cursor: [length] in ganzen Noten (null = ganzer Takt).
  /// Beim Kürzen fallen zuerst Pausen am Anfang weg (der Auftakt steht am Ende des Takts),
  /// sonst wird hinten gekürzt; beim Verlängern kommen Pausen an den Anfang.
  void setPartial(Fraction? length) {
    final bar = cursor.bar;
    final mb = _score.masterBars[bar];
    final full = mb.time.length;
    if (length != null && (length <= Fraction.zero || length >= full)) length = null;
    final target = length ?? full;
    if (target == mb.length) return;
    _begin();
    final old = mb.length;
    _score.masterBars[bar] = mb.copyWith(partial: length, clearPartial: length == null);
    for (final t in _score.tracks) {
      if (bar >= t.bars.length) continue;
      for (final v in t.bars[bar].voices) {
        if (target > old) {
          v.beats.insertAll(0, _rests(target - old));
          continue;
        }
        // Pausen am Anfang zusammenzählen
        var lead = Fraction.zero;
        var i = 0;
        while (i < v.beats.length && v.beats[i].isRest && v.beats[i].grace == GraceType.none) {
          lead = lead + v.beats[i].duration.length;
          i++;
        }
        final drop = old - target;
        if (lead >= drop) {
          v.beats
            ..removeRange(0, i)
            ..insertAll(0, _rests(lead - drop));
        }
      }
      _refit(t.bars[bar], target);
    }
    _done();
  }

  /// Tonart ab dem Takt am Cursor (bis zum nächsten Wechsel).
  void setKey(KeySignature key) {
    _begin();
    final start = cursor.bar;
    final old = _score.masterBars[start].key;
    for (var b = start; b < _score.masterBars.length; b++) {
      final mb = _score.masterBars[b];
      if (b > start && mb.key != old) break;
      _score.masterBars[b] = mb.copyWith(key: key);
    }
    _done();
  }

  /// Tempo ab dem Takt am Cursor.
  void setTempo(double bpm) {
    _begin();
    final bar = cursor.bar;
    _score.tempos.removeWhere((t) => t.bar == bar && t.position == 0);
    _score.tempos.add(TempoMark(bar: bar, bpm: bpm));
    _score.tempos.sort((a, b) => a.bar.compareTo(b.bar));
    _done();
  }

  /// Stelle des Schlags (Takt, Index) als Anteil des Takts (0..1).
  double _fracOf(int bar, int beat) {
    final len = barLength(bar).toDouble();
    return len <= 0 ? 0 : (onsetOf(bar, beat).toDouble() / len).clamp(0.0, 1.0);
  }

  /// Ende des Schlags (Takt, Index) als Anteil des Takts.
  double _fracEnd(int bar, int beat) {
    final beats = beatsOf(bar);
    if (beat >= beats.length) return 1;
    final len = barLength(bar).toDouble();
    final end = onsetOf(bar, beat) + beats[beat].duration.length;
    return len <= 0 ? 1 : (end.toDouble() / len).clamp(0.0, 1.0);
  }

  /// rit. ([slower]) bzw. accel. über die Auswahl, ohne Auswahl vom Cursor bis zum Ende des nächsten Takts.
  /// Liegt der Cursor schon in einem solchen Bereich derselben Art, wird er entfernt.
  void toggleTempoRamp({required bool slower, double? factor}) {
    final (a, b) = selection ?? (cursor, cursor);
    final at = rampAt(a.bar, _fracOf(a.bar, a.beat));
    _begin();
    if (at != null && at.slower == slower) {
      _score.ramps.remove(at);
      _done();
      return;
    }
    final last = _score.masterBars.length - 1;
    final ramp = selection == null
        ? TempoRamp(
            bar: a.bar,
            position: _fracOf(a.bar, a.beat),
            endBar: math.min(a.bar + 1, last),
            factor: factor ?? (slower ? 0.75 : 1.25),
          )
        : TempoRamp(
            bar: a.bar,
            position: _fracOf(a.bar, a.beat),
            endBar: b.bar,
            endPosition: _fracEnd(b.bar, b.beat),
            factor: factor ?? (slower ? 0.75 : 1.25),
          );
    if (at != null) _score.ramps.remove(at);
    _score.ramps
      ..add(ramp)
      ..sort((p, q) => p.bar != q.bar ? p.bar.compareTo(q.bar) : p.position.compareTo(q.position));
    _done();
  }

  /// rit./accel., in dem die Stelle (Takt, Anteil) liegt.
  TempoRamp? rampAt(int bar, double frac) {
    for (final r in _score.ramps) {
      final afterStart = bar > r.bar || (bar == r.bar && frac >= r.position - 1e-9);
      final beforeEnd = bar < r.endBar || (bar == r.endBar && frac < r.endPosition - 1e-9);
      if (afterStart && beforeEnd) return r;
    }
    return null;
  }

  /// rit./accel. am Cursor (oder null).
  TempoRamp? get rampAtCursor => rampAt(cursor.bar, _fracOf(cursor.bar, cursor.beat));

  /// Stärke des rit./accel. am Cursor ändern (Tempo am Ende im Verhältnis zum Anfang).
  void setRampFactor(double factor) {
    final r = rampAtCursor;
    if (r == null) return;
    _begin();
    final i = _score.ramps.indexOf(r);
    _score.ramps[i] = r.copyWith(factor: factor.clamp(0.2, 4.0));
    _done();
  }

  /// „a tempo“ am Anfang des Takts am Cursor (nochmals = weg).
  void toggleATempo() {
    final bar = cursor.bar;
    _begin();
    final had = _score.tempos.where((t) => t.bar == bar && t.aTempo).toList();
    if (had.isNotEmpty) {
      _score.tempos.removeWhere(had.contains);
    } else {
      TempoMark? plain;
      for (final t in _score.tempos) {
        if (t.bar <= bar && !t.aTempo) plain = t;
      }
      _score.tempos.removeWhere((t) => t.bar == bar && t.position == 0);
      _score.tempos.add(
        TempoMark(
          bar: bar,
          bpm: plain?.bpm ?? 120,
          unit: plain?.unit ?? NoteValue.quarter,
          dotted: plain?.dotted ?? false,
          aTempo: true,
        ),
      );
      _score.tempos.sort((a, b) => a.bar.compareTo(b.bar));
    }
    _done();
  }

  double get tempoAtCursor {
    double bpm = 120;
    for (final t in _score.tempos) {
      if (t.bar <= cursor.bar) bpm = t.bpm;
    }
    return bpm;
  }

  void toggleRepeatStart() {
    _begin();
    final mb = _score.masterBars[cursor.bar];
    _score.masterBars[cursor.bar] = mb.copyWith(repeatStart: !mb.repeatStart);
    _done();
  }

  /// Wiederholungsende: wie oft insgesamt gespielt wird (0 = keines).
  void setRepeatEnd(int times) {
    _begin();
    final mb = _score.masterBars[cursor.bar];
    _score.masterBars[cursor.bar] = mb.copyWith(repeatEnd: times < 2 ? 0 : times);
    _done();
  }

  void toggleDoubleBar() {
    _begin();
    final mb = _score.masterBars[cursor.bar];
    _score.masterBars[cursor.bar] = mb.copyWith(doubleBar: !mb.doubleBar);
    _done();
  }

  /// Swing ein oder aus: für die ausgewählten Takte, sonst ab dem Takt am Cursor bis zum Schluss.
  void setSwing(bool on) {
    _begin();
    final s = selection;
    final from = s?.$1.bar ?? cursor.bar;
    final to = s?.$2.bar ?? _score.masterBars.length - 1;
    for (var b = from; b <= to; b++) {
      _score.masterBars[b] = _score.masterBars[b].copyWith(swing: on);
    }
    _done();
  }

  /// Formteil (z. B. „Refrain“) ab dem Takt am Cursor; leer = entfernen.
  void setSection(String label) {
    _begin();
    final mb = _score.masterBars[cursor.bar];
    final l = label.trim();
    _score.masterBars[cursor.bar] = l.isEmpty
        ? mb.copyWith(clearSection: true)
        : mb.copyWith(section: Section(text: l));
    _done();
  }

  /// Titel, Untertitel und Interpret.
  void setInfo({String? title, String? subtitle, String? artist}) =>
      setScoreInfo(_score.info.copyWith(title: title, subtitle: subtitle, artist: artist));

  /// Alle Angaben zum Stück (Titel, Interpret, Album, Text, Musik, Copyright …).
  void setScoreInfo(ScoreInfo info) {
    _begin();
    _score = _score.copyWith(info: info);
    _done();
  }

  // ───────────────────────── Layout: Verschieben ─────────────────────────

  /// Ansicht, deren Layout die Befehle zum Verschieben und Umbrechen ändern ('score' = Partitur,
  /// 'part0', 'part1' … = Einzelstimme der Spur). Die App setzt sie beim Wechsel der Ansicht.
  String layoutView = 'part0';

  /// Die Ansicht bekommt ihr eigenes Layout: beim ersten Ändern eine Kopie des gemeinsamen.
  void _ownLayout() {
    final v = layoutView;
    if (_score.ownLayouts.contains(v)) return;
    final mbs = _score.masterBars;
    for (var i = 0; i < mbs.length; i++) {
      final mb = mbs[i];
      mbs[i] = mb.copyWith(
        viewBreaks: {
          for (final e in mb.viewBreaks.entries)
            if (e.key != v) e.key: e.value,
          if (mb.breakAfter != 0) v: mb.breakAfter,
        },
        viewNudges: {
          for (final e in mb.viewNudges.entries)
            if (e.key != v) e.key: e.value,
          if (mb.nudges.isNotEmpty) v: {...mb.nudges},
        },
      );
    }
    _score.viewNudges[v] = {..._score.nudges};
    _score.ownLayouts.add(v);
  }

  /// Umbruch nach Takt [bar] in der Ansicht [layoutView].
  int _breakOf(int bar) => _score.breakAt(layoutView, bar);

  void _setBreakOf(int bar, int kind) {
    final mb = _score.masterBars[bar];
    _score.masterBars[bar] = mb.copyWith(
      viewBreaks: {
        for (final e in mb.viewBreaks.entries)
          if (e.key != layoutView) e.key: e.value,
        if (kind != 0) layoutView: kind,
      },
    );
  }

  /// Wie weit ein Element von Hand verschoben ist (Kopf, Zeilen, Formteile und Tempo in der Ansicht
  /// [layoutView]; Zeichen an Schlägen gelten überall).
  Nudge nudgeOf(LayoutRef ref) {
    if (ref.bar == null) return _score.headNudge(layoutView, ref.key);
    if (ref.beat == null) return _score.barNudge(layoutView, ref.bar!, ref.key);
    final b = _beatAt(ref);
    return b?.nudges[ref.key] ?? Nudge.zero;
  }

  Beat? _beatAt(LayoutRef ref) {
    final t = ref.track ?? track, bar = ref.bar!, v = ref.voice ?? 0, i = ref.beat!;
    if (t >= _score.tracks.length || bar >= _score.tracks[t].bars.length) return null;
    final voices = _score.tracks[t].bars[bar].voices;
    if (v >= voices.length || i < 0 || i >= voices[v].beats.length) return null;
    return voices[v].beats[i];
  }

  /// Element verschieben (Nudge.zero = zurück an den Platz, den der Notensatz wählt).
  /// [joinUndo]: gehört zum vorigen Schritt (Ziehen mit Vorschau = ein Rückgängig-Schritt).
  void setNudge(LayoutRef ref, Nudge n, {bool joinUndo = false}) {
    if (ref.key == 'system') n = Nudge(0, n.dy); // Zeilen nur hoch und runter
    if (nudgeOf(ref) == n) return;
    Map<String, Nudge> put(Map<String, Nudge> m) {
      final out = {...m};
      if (n.isZero) {
        out.remove(ref.key);
      } else {
        out[ref.key] = n;
      }
      return out;
    }

    if (ref.bar != null && ref.beat != null && _beatAt(ref) == null) return;
    if (!joinUndo || _undo.isEmpty) _begin();
    final v = layoutView;
    if (ref.bar == null) {
      _ownLayout();
      _score.viewNudges[v] = put(_score.viewNudges[v] ?? const {});
    } else if (ref.beat == null) {
      _ownLayout();
      final mb = _score.masterBars[ref.bar!];
      _score.masterBars[ref.bar!] = mb.copyWith(viewNudges: {...mb.viewNudges, v: put(mb.viewNudges[v] ?? const {})});
    } else {
      final beats = _score.tracks[ref.track ?? track].bars[ref.bar!].voices[ref.voice ?? 0].beats;
      beats[ref.beat!] = beats[ref.beat!].copyWith(nudges: put(beats[ref.beat!].nudges));
    }
    _done();
  }

  // ───────────────────────── Aussehen und Inhalt der Texte ─────────────────────────

  /// Textart eines Elements (Schlüssel aus [textKinds]); null = kein Text.
  static String? textKindOf(LayoutRef ref) {
    const head = {'title', 'subtitle', 'artist', 'album', 'credits', 'tabber', 'instructions', 'copyright', 'part'};
    if (ref.bar == null) return head.contains(ref.key) ? ref.key : null;
    if (ref.beat == null) return ref.key == 'section' || ref.key == 'tempo' ? ref.key : null;
    return const {'chord', 'text', 'lyrics'}.contains(ref.key) ? ref.key : null;
  }

  /// Gilt das Aussehen nur für dieses eine Element? (Kopf und Fuss gibt es nur einmal: dort gilt
  /// es für die Textart.)
  static bool ownLook(LayoutRef ref) => ref.bar != null && textKindOf(ref) != null;

  /// Eigene Angaben eines Elements (im Kopf: die der Textart).
  TextLook lookOf(LayoutRef ref) {
    final kind = textKindOf(ref);
    if (kind == null) return TextLook.none;
    if (ref.bar == null) return _score.pageSetup.lookOf(kind);
    if (ref.beat == null) {
      return ref.bar! < _score.masterBars.length
          ? _score.masterBars[ref.bar!].looks[kind] ?? TextLook.none
          : TextLook.none;
    }
    return _beatAt(ref)?.looks[kind] ?? TextLook.none;
  }

  /// Aussehen eines einzelnen Elements setzen (leer = wie die Textart).
  void setLook(LayoutRef ref, TextLook look, {bool joinUndo = false}) {
    final kind = textKindOf(ref);
    if (kind == null || lookOf(ref) == look) return;
    if (ref.bar == null) {
      setTextLook(kind, look, joinUndo: joinUndo);
      return;
    }
    Map<String, TextLook> put(Map<String, TextLook> m) => {
      for (final e in m.entries)
        if (e.key != kind) e.key: e.value,
      if (!look.isEmpty) kind: look,
    };
    if (ref.beat == null) {
      if (ref.bar! >= _score.masterBars.length) return;
      if (!joinUndo || _undo.isEmpty) _begin();
      final mb = _score.masterBars[ref.bar!];
      _score.masterBars[ref.bar!] = mb.copyWith(looks: put(mb.looks));
    } else {
      if (_beatAt(ref) == null) return;
      if (!joinUndo || _undo.isEmpty) _begin();
      final beats = _score.tracks[ref.track ?? track].bars[ref.bar!].voices[ref.voice ?? 0].beats;
      beats[ref.beat!] = beats[ref.beat!].copyWith(looks: put(beats[ref.beat!].looks));
    }
    _done();
  }

  /// Aussehen einer ganzen Textart (Seite einrichten → Texte).
  void setTextLook(String kind, TextLook look, {bool joinUndo = false}) {
    if (_score.pageSetup.lookOf(kind) == look) return;
    setPageSetup(_score.pageSetup.withLook(kind, look), joinUndo: joinUndo);
  }

  /// Alle eigenen Angaben an einzelnen Elementen weg (Akkorde, Texte, Liedtext, Formteile, Tempo).
  void clearElementLooks() {
    bool any =
        _score.masterBars.any((m) => m.looks.isNotEmpty) ||
        _score.tracks.any((t) => t.bars.any((b) => b.voices.any((v) => v.beats.any((x) => x.looks.isNotEmpty))));
    if (!any) return;
    _begin();
    for (var i = 0; i < _score.masterBars.length; i++) {
      if (_score.masterBars[i].looks.isNotEmpty) _score.masterBars[i] = _score.masterBars[i].copyWith(looks: const {});
    }
    for (final t in _score.tracks) {
      for (final b in t.bars) {
        for (final v in b.voices) {
          for (var i = 0; i < v.beats.length; i++) {
            if (v.beats[i].looks.isNotEmpty) v.beats[i] = v.beats[i].copyWith(looks: const {});
          }
        }
      }
    }
    _done();
  }

  /// Text eines Elements, wie man ihn ändern kann (null = lässt sich hier nicht ändern).
  String? textOf(LayoutRef ref) {
    final i = _score.info;
    if (ref.bar == null) {
      return switch (ref.key) {
        'title' => i.title,
        'subtitle' => i.subtitle,
        'artist' => i.artist,
        'album' => i.album,
        'instructions' => i.instructions,
        'copyright' => i.copyright,
        'tabber' => i.tabber,
        'part' => (ref.track ?? track) < _score.tracks.length ? _score.tracks[ref.track ?? track].name : null,
        _ => null,
      };
    }
    if (ref.beat == null) {
      if (ref.key != 'section' || ref.bar! >= _score.masterBars.length) return null;
      return _score.masterBars[ref.bar!].section?.label ?? '';
    }
    final b = _beatAt(ref);
    if (b == null) return null;
    return switch (ref.key) {
      'chord' => b.chordId == null ? '' : (_score.tracks[ref.track ?? track].chords[b.chordId!]?.name ?? ''),
      'text' => b.text ?? '',
      'lyrics' => b.lyrics.isEmpty ? '' : b.lyrics.first,
      _ => null,
    };
  }

  /// Text eines Elements ändern (Kopf und Fuss, Formteil, Akkord, Text, Liedtext der ersten Strophe).
  /// Bei Zeichen an Schlägen geht der Cursor dorthin.
  void setTextOf(LayoutRef ref, String text) {
    if (textOf(ref) == null || textOf(ref) == text) return;
    final i = _score.info;
    if (ref.bar == null) {
      if (ref.key == 'part') {
        setTrackInfo(ref.track ?? track, name: text.trim());
        return;
      }
      setScoreInfo(switch (ref.key) {
        'title' => i.copyWith(title: text.trim()),
        'subtitle' => i.copyWith(subtitle: text.trim()),
        'artist' => i.copyWith(artist: text.trim()),
        'album' => i.copyWith(album: text.trim()),
        'instructions' => i.copyWith(instructions: text.trim()),
        'copyright' => i.copyWith(copyright: text.trim()),
        _ => i.copyWith(tabber: text.trim()),
      });
      return;
    }
    if (ref.beat == null) {
      cursor = cursor.copyWith(bar: ref.bar!, beat: 0);
      setSection(text);
      return;
    }
    track = ref.track ?? track;
    voice = ref.voice ?? 0;
    cursor = cursor.copyWith(bar: ref.bar!, beat: ref.beat!);
    anchor = null;
    switch (ref.key) {
      case 'chord':
        setChord(text);
      case 'text':
        setText(text);
      default:
        setLyric(text);
    }
  }

  // ───────────────────────── Ausblenden ─────────────────────────

  /// Ist das Element ausgeblendet (am Bildschirm grau, beim Drucken nicht zu sehen)?
  bool isHidden(LayoutRef ref) => _score.isHidden(ref);

  /// Element ein- bzw. ausblenden: Angaben im Kopf und Fuss, Griffbilder, Formteil, Tempo und die
  /// Zeichen an einem Schlag (Akkord, Text, Dynamik, Liedtext, Fingersatz, P.M., let ring, Bogen,
  /// Hinweise, Bending, Gabel, Pause). Gilt in allen Ansichten.
  void setHidden(LayoutRef ref, bool hide) {
    if (isHidden(ref) == hide) return;
    Set<String> put(Set<String> set) => hide ? {...set, ref.key} : ({...set}..remove(ref.key));
    final bar = ref.bar;
    if (bar != null && ref.beat != null && _beatAt(ref) == null) return;
    if (bar != null && ref.key == 'tempo' && !_score.tempos.any((t) => t.bar == bar)) return;
    _begin();
    if (bar == null) {
      final next = put(_score.hidden);
      _score.hidden
        ..clear()
        ..addAll(next);
    } else if (ref.key == 'tempo') {
      for (var i = 0; i < _score.tempos.length; i++) {
        final t = _score.tempos[i];
        if (t.bar != bar) continue;
        _score.tempos[i] = TempoMark(
          bar: t.bar,
          position: t.position,
          bpm: t.bpm,
          unit: t.unit,
          dotted: t.dotted,
          visible: !hide,
          aTempo: t.aTempo,
        );
      }
    } else if (ref.beat == null) {
      final mb = _score.masterBars[bar];
      _score.masterBars[bar] = mb.copyWith(hidden: put(mb.hidden));
    } else {
      final beats = _score.tracks[ref.track ?? track].bars[bar].voices[ref.voice ?? 0].beats;
      beats[ref.beat!] = beats[ref.beat!].copyWith(hidden: put(beats[ref.beat!].hidden));
    }
    _done();
  }

  void toggleHidden(LayoutRef ref) => setHidden(ref, !isHidden(ref));

  /// Pausen, um die es geht: in der Auswahl, sonst alle im Takt am Cursor (Stimme am Cursor).
  List<(int, int)> get _restTargets {
    final out = <(int, int)>[];
    final s = selection;
    final where = s == null ? [for (var i = 0; i < beatsOf(cursor.bar).length; i++) (cursor.bar, i)] : _range(s);
    for (final (bar, i) in where) {
      final beats = beatsOf(bar);
      if (i < beats.length && beats[i].isRest && beats[i].grace == GraceType.none) out.add((bar, i));
    }
    return out;
  }

  /// Sind die Pausen in der Auswahl (sonst im Takt am Cursor) ausgeblendet?
  bool get restsHidden {
    final t = _restTargets;
    return t.isNotEmpty && t.every((p) => beatsOf(p.$1)[p.$2].hidden.contains('rest'));
  }

  /// Gibt es dort Pausen?
  bool get hasRests => _restTargets.isNotEmpty;

  /// Pausen der Auswahl (sonst des ganzen Takts am Cursor) aus- bzw. wieder einblenden: so bleibt ein
  /// Takt leer, zum Beispiel zum Ausfüllen von Hand.
  void toggleRestsHidden() {
    final targets = _restTargets;
    if (targets.isEmpty) return;
    final hide = !restsHidden;
    _begin();
    for (final (bar, i) in targets) {
      final beats = beatsOf(bar);
      final b = beats[i];
      beats[i] = b.copyWith(hidden: hide ? {...b.hidden, 'rest'} : ({...b.hidden}..remove('rest')));
    }
    _done();
  }

  /// Kennung für Volti setzen (beim ersten Senden). Kein Schritt zum Rückgängigmachen, aber das Stück
  /// gilt als geändert und wird gesichert.
  void setVoltiId(String id) {
    if (_score.voltiId == id) return;
    _score.voltiId = id;
    revision++;
  }

  /// Alle von Hand verschobenen Zeilen zurück an ihren Platz (in dieser Ansicht).
  void clearSystemNudges() {
    final n = _score.masterBars.length;
    if (!List.generate(n, (i) => _score.barNudge(layoutView, i, 'system')).any((x) => !x.isZero)) return;
    _begin();
    _ownLayout();
    final v = layoutView;
    for (var i = 0; i < n; i++) {
      final mb = _score.masterBars[i];
      final own = mb.viewNudges[v];
      if (own == null || !own.containsKey('system')) continue;
      _score.masterBars[i] = mb.copyWith(
        viewNudges: {
          ...mb.viewNudges,
          v: {...own}..remove('system'),
        },
      );
    }
    _done();
  }

  /// Umbruch nach Takt [bar] setzen (0 automatisch, 1 neue Zeile, 2 neue Seite, −1 mit dem nächsten zusammen).
  void setBreak(int bar, int kind) {
    if (bar < 0 || bar >= _score.masterBars.length || _breakOf(bar) == kind) return;
    _begin();
    _ownLayout();
    _setBreakOf(bar, kind);
    _done();
  }

  /// Einen Takt mehr auf die Zeile, die mit Takt [last] endet: der erste Takt der nächsten Zeile
  /// (die bis [nextLast] reicht) kommt herauf. Die Zeilen danach bleiben, wie sie sind.
  void lineMore(int last, int nextLast) {
    final n = _score.masterBars.length;
    if (last + 1 >= n || nextLast <= last || nextLast >= n) return;
    _begin();
    _ownLayout();
    final page = _breakOf(last) == 2;
    _setBreakOf(last, -1);
    // Die Zeile endet jetzt nach dem herübergeholten Takt (eine neue Seite bleibt nach der Zeile)
    _setBreakOf(last + 1, page ? 2 : 1);
    // Die nächste Zeile endet weiterhin dort, wo sie bisher endete
    if (nextLast > last + 1 && _breakOf(nextLast) < 1) _setBreakOf(nextLast, 1);
    _done();
  }

  /// Einen Takt weniger auf der Zeile [first]..[last]: der letzte Takt wandert an den Anfang der
  /// nächsten Zeile (die bis [nextLast] reicht; null = es gibt keine, dann entsteht eine neue).
  void lineLess(int first, int last, int? nextLast) {
    final n = _score.masterBars.length;
    if (last <= first || last >= n) return;
    _begin();
    _ownLayout();
    final page = _breakOf(last) == 2;
    _setBreakOf(last - 1, page ? 2 : 1);
    if (nextLast != null && nextLast > last && nextLast < n) {
      // Die nächste Zeile behält ihre Takte und nimmt den gewanderten dazu
      for (var b = last; b < nextLast; b++) {
        _setBreakOf(b, -1);
      }
      if (_breakOf(nextLast) < 1) _setBreakOf(nextLast, 1);
    } else if (_breakOf(last) != 0) {
      _setBreakOf(last, 0);
    }
    _done();
  }

  /// Neue Seite nach der Zeile, die mit Takt [last] endet (ein/aus; aus = die Zeile endet trotzdem dort).
  void togglePageAfter(int last) {
    if (last < 0 || last >= _score.masterBars.length) return;
    _begin();
    _ownLayout();
    _setBreakOf(last, _breakOf(last) == 2 ? 1 : 2);
    _done();
  }

  /// Alle Verschiebungen und von Hand gesetzten Umbrüche im Stück zurücksetzen.
  void resetAllNudges() {
    _begin();
    // Kopf, Zeilen, Formteile, Tempo und Umbrüche: in dieser Ansicht zurück auf den Grundwert
    _ownLayout();
    final v = layoutView;
    _score.viewNudges.remove(v);
    for (var i = 0; i < _score.masterBars.length; i++) {
      final mb = _score.masterBars[i];
      if (mb.viewNudges.containsKey(v) || mb.viewBreaks.containsKey(v)) {
        _score.masterBars[i] = mb.copyWith(
          viewNudges: {...mb.viewNudges}..remove(v),
          viewBreaks: {...mb.viewBreaks}..remove(v),
        );
      }
    }
    for (final t in _score.tracks) {
      for (final bar in t.bars) {
        for (final v in bar.voices) {
          for (var i = 0; i < v.beats.length; i++) {
            if (v.beats[i].nudges.isNotEmpty) v.beats[i] = v.beats[i].copyWith(nudges: const {});
          }
        }
      }
    }
    _done();
  }

  /// Seite einrichten. [joinUndo]: mit dem vorigen Schritt zusammen rückgängig machen
  /// (beim Verstellen eines Reglers entsteht so nur ein Schritt).
  void setPageSetup(PageSetup setup, {bool joinUndo = false}) {
    if (!joinUndo || _undo.isEmpty) _begin();
    _score.pageSetup = setup;
    _done();
  }

  /// Schreibweise der Akkordsymbole für das ganze Stück.
  void setChordStyle(ChordStyle style) {
    _begin();
    _score.chordStyle = style;
    _done();
  }

  // ───────────────────────── Transponieren ─────────────────────────

  /// Das ganze Stück um [semitones] Halbtöne transponieren (Tonarten mit).
  void transposeAll(int semitones) {
    if (semitones == 0) return;
    _begin();
    for (var b = 0; b < _score.masterBars.length; b++) {
      final mb = _score.masterBars[b];
      var f = mb.key.fifths + 7 * semitones;
      f = ((f + 6) % 12 + 12) % 12 - 6; // in −6 … +5
      if (f == -6 && semitones > 0) f = 6;
      _score.masterBars[b] = mb.copyWith(key: KeySignature(f, minor: mb.key.minor));
    }
    final saved = track;
    for (var ti = 0; ti < _score.tracks.length; ti++) {
      final t = _score.tracks[ti];
      if (t.percussion) continue;
      track = ti;
      for (var b = 0; b < t.bars.length; b++) {
        final fifths = _score.masterBars[b].key.fifths;
        for (final v in t.bars[b].voices) {
          for (var i = 0; i < v.beats.length; i++) {
            final beat = v.beats[i];
            if (beat.isRest) continue;
            v.beats[i] = beat.copyWith(notes: [for (final n in beat.notes) _shiftSpelled(n, semitones, fifths)]);
          }
        }
      }
      // Akkordsymbole mit
      for (final e in t.chords.entries.toList()) {
        t.chords[e.key] = ChordDef(
          name: transposeChordName(e.value.name, semitones, _score.masterBars.first.key.fifths),
        );
      }
    }
    track = saved;
    _done();
  }

  Note _shiftSpelled(Note n, int semitones, int fifths) {
    final concert = Pitch.fromMidi(n.pitch.midi + semitones, fifths: fifths);
    final written = _writtenFor(concert, fifths);
    var out = n.copyWith(pitch: concert, written: written, clearWritten: written == concert);
    if (n.string != null && stringed) {
      final place = _place(concert.midi, preferString: n.string);
      out = place == null ? out : out.copyWith(string: place.$1, fret: place.$2);
    }
    return out;
  }

  /// Akkordname um [semitones] verschieben (Grundton und Bass), z. B. „D/F#“ → „E/G#“.
  static String transposeChordName(String name, int semitones, int fifths) {
    const sharps = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
    const flats = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];
    String shift(String note) {
      const base = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11, 'H': 11};
      var pc = base[note[0]]!;
      if (note.length > 1 && (note[1] == '#' || note[1] == '♯')) pc++;
      if (note.length > 1 && (note[1] == 'b' || note[1] == '♭')) pc--;
      pc = (pc + semitones) % 12;
      if (pc < 0) pc += 12;
      final out = (fifths < 0 ? flats : sharps)[pc];
      return note[0] == 'H' && out == 'B' ? 'H' : out;
    }

    return name.replaceAllMapped(RegExp(r'(^|/)([A-H][#b♯♭]?)'), (m) => '${m[1]}${shift(m[2]!)}');
  }

  // ───────────────────────── Kopieren und Einfügen ─────────────────────────

  /// Die ausgewählten Schläge (bzw. den Schlag am Cursor).
  List<Beat> copy() => [for (final (bar, i) in _targets) beatsOf(bar)[i]];

  /// Ausgewählte Schläge kopieren und zu Pausen machen.
  List<Beat> cut() {
    final c = copy();
    toRest();
    return c;
  }

  /// Schläge ab dem Cursor einsetzen (überschreibt; neue Takte am Ende nach Bedarf).
  void paste(List<Beat> beats) {
    if (beats.isEmpty) return;
    _begin();
    anchor = null;
    var bar = cursor.bar;
    var from = cursorOnset;
    for (final b in beats) {
      if (b.grace != GraceType.none) continue;
      if (from >= barLength(bar)) {
        bar++;
        from = Fraction.zero;
        if (bar >= _score.masterBars.length) _insertBarsRaw(bar, 1);
      }
      final d = _fit(b.duration, barLength(bar) - from);
      _replace(bar, from, from + d.length, [b.copyWith(duration: d)]);
      from = from + d.length;
    }
    cursor = cursor.copyWith(bar: bar);
    // Cursor hinter das Eingefügte
    setCursor(bar, from.toDouble() - 1e-6);
    _done();
  }

  // ───────────────────────── Aufräumen ─────────────────────────

  /// Bögen nachführen: Haltebogen-Anfang am Ton vor einem gebundenen Ton,
  /// gebundene Töne mit derselben Tonhöhe, Ziel von Hammer-on/Pull-off.
  void _normalize() {
    for (var v = 0; v < maxVoices; v++) {
      _normalizeVoice(v);
    }
  }

  void _normalizeVoice(int v) {
    final t = _track;
    final last = <String, (int, int, int)>{}; // Saite/Ton → (Takt, Schlag, Note)
    Beat? prevBeat;
    int? prevBar, prevIdx;
    for (var bar = 0; bar < t.bars.length && bar < _score.masterBars.length; bar++) {
      if (t.bars[bar].voices.length <= v) {
        prevBeat = null;
        continue;
      }
      final beats = t.bars[bar].voices[v].beats;
      for (var i = 0; i < beats.length; i++) {
        final b = beats[i];
        if (b.grace != GraceType.none) continue;
        var notes = b.notes;
        var changed = false;
        final prevNotes = prevBeat?.notes ?? const <Note>[];
        String key(Note n) => n.string != null ? 's${n.string}' : 'p${n.pitch.midi}';
        final newNotes = <Note>[];
        for (final n in notes) {
          var m = n;
          final p =
              prevNotes.where((x) => key(x) == key(n)).firstOrNull ??
              (n.tieDestination ? prevNotes.where((x) => x.pitch.midi == n.pitch.midi).firstOrNull : null);
          if (n.tieDestination && p != null) {
            if (m.pitch != p.pitch || m.fret != p.fret || m.written != p.written) {
              m = m.copyWith(pitch: p.pitch, written: p.written, clearWritten: p.written == null, fret: p.fret);
            }
          } else if (n.tieDestination && p == null) {
            m = m.copyWith(tieDestination: false);
          }
          final shouldHammerTo = p != null && p.hammerOrigin && !n.tieDestination;
          if (m.hammerDestination != shouldHammerTo) m = m.copyWith(hammerDestination: shouldHammerTo);
          if (!identical(m, n)) changed = true;
          newNotes.add(m);
        }
        if (changed) {
          notes = newNotes;
          beats[i] = b.copyWith(notes: notes);
        }
        // Haltebogen-Anfang am vorigen Schlag nachführen
        if (prevBeat != null && prevBar != null && prevIdx != null) {
          final pb = t.bars[prevBar].voices[v].beats;
          final pv = pb[prevIdx];
          var pChanged = false;
          final fixed = <Note>[
            for (final x in pv.notes)
              () {
                final tied = notes.any((n) => n.tieDestination && key(n) == key(x));
                if (x.tieOrigin != tied) {
                  pChanged = true;
                  return x.copyWith(tieOrigin: tied);
                }
                return x;
              }(),
          ];
          if (pChanged) pb[prevIdx] = pv.copyWith(notes: fixed);
        }
        prevBeat = beats[i];
        prevBar = bar;
        prevIdx = i;
      }
    }
    last.clear();
  }

  // ───────────────────────── Schnell-Eingaben ─────────────────────────

  /// Nummer des Akkords [name] in der Spur (neu angelegt, wenn nötig).
  int _chordId(String name) {
    final chords = _track.chords;
    final id = chords.entries.where((e) => e.value.name == name).map((e) => e.key).firstOrNull;
    if (id != null) return id;
    final next = chords.isEmpty ? 0 : chords.keys.reduce(math.max) + 1;
    chords[next] = ChordDef(name: name);
    return next;
  }

  /// Index des Schlags, der in [bar] genau bei [onset] beginnt. Liegt dort
  /// mitten in einer Pause, wird sie geteilt; mitten in einem Ton gilt dieser.
  int _beatStartingAt(int bar, Fraction onset) {
    final beats = beatsOf(bar);
    var t = Fraction.zero;
    for (var i = 0; i < beats.length; i++) {
      final b = beats[i];
      if (b.grace != GraceType.none) continue;
      final e = t + b.duration.length;
      if (t == onset) return i;
      if (onset > t && onset < e) {
        if (!b.isRest) return i;
        final before = _restsAt(t, onset - t);
        // Akkord, Text usw. der geteilten Pause bleiben am ersten Teil
        if (before.isNotEmpty) before[0] = b.copyWith(duration: before[0].duration);
        final first = _replace(bar, t, e, [...before, ..._restsAt(onset, e - onset)]);
        return first + before.length;
      }
      t = e;
    }
    return math.max(0, beats.length - 1);
  }

  /// Akkordzeile zerlegen: Takte mit `|` getrennt, darin die Akkorde mit
  /// Leerzeichen; `%` wiederholt den vorigen Takt, `-` oder `.` hält einen
  /// Platz frei. Ohne `|` ist jeder Akkord ein Takt.
  static List<List<String>> parseChordLine(String text) {
    final t = text.trim();
    if (t.isEmpty) return const [];
    final bars = <List<String>>[];
    final parts = t.contains('|') ? t.split(RegExp(r'[|\n]')) : t.split(RegExp(r'\s+'));
    for (final part in parts) {
      final words = part.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      if (words.isEmpty) continue;
      if (words.length == 1 && words.first == '%') {
        bars.add(bars.isEmpty ? const ['-'] : [...bars.last]);
      } else {
        bars.add(words);
      }
    }
    return bars;
  }

  /// Akkorde ab dem Takt am Cursor setzen, ein Eintrag von [parseChordLine]
  /// pro Takt, die Akkorde eines Takts gleichmässig auf die Schläge verteilt.
  /// Fehlen Takte, kommen leere dazu. Gibt den ersten und letzten Takt zurück.
  (int, int)? setChordLine(String text) {
    final bars = parseChordLine(text);
    if (bars.isEmpty) return null;
    _begin();
    final from = cursor.bar;
    final missing = from + bars.length - _score.masterBars.length;
    if (missing > 0) _insertBarsRaw(_score.masterBars.length, missing);
    for (var k = 0; k < bars.length; k++) {
      final bar = from + k;
      final beats = beatsOf(bar);
      for (var i = 0; i < beats.length; i++) {
        if (beats[i].chordId != null) beats[i] = beats[i].copyWith(clearChord: true);
      }
      final slots = bars[k];
      final len = barLength(bar);
      final unit = Fraction(1, _score.masterBars[bar].time.beatType);
      for (var j = 0; j < slots.length; j++) {
        final name = slots[j];
        if (name == '-' || name == '.' || name == '%') continue;
        // Gleichmässig verteilt, auf den Schlag abgerundet
        final exact = len.scale(j, slots.length);
        final onset = unit.scale((exact / unit).n ~/ (exact / unit).d);
        final i = _beatStartingAt(bar, onset);
        final b = beatsOf(bar)[i];
        beatsOf(bar)[i] = b.copyWith(chordId: _chordId(name));
      }
    }
    final to = from + bars.length - 1;
    _done();
    return (from, to);
  }

  /// Akkord, der bei [bar]/[onset] gilt (der letzte davor, auch aus früheren Takten).
  String? chordAt(int bar, Fraction onset) {
    for (var b = bar; b >= 0; b--) {
      final beats = beatsOf(b);
      var t = Fraction.zero;
      String? last;
      for (final beat in beats) {
        if (beat.grace != GraceType.none) continue;
        if (b == bar && t > onset) break;
        final id = beat.chordId;
        if (id != null) last = _track.chords[id]?.name ?? last;
        t = t + beat.duration.length;
      }
      if (last != null) return last;
    }
    return null;
  }

  Note _fretNote(int bar, int string, int fret) {
    final st = _track.staff;
    final fifths = _score.masterBars[bar].key.fifths;
    final concert = Pitch.fromMidi(st.tuning[string] + st.capo + fret, fifths: fifths);
    final written = _writtenFor(concert, fifths);
    return Note(pitch: concert, written: written == concert ? null : written, string: string, fret: fret);
  }

  /// Begleitung nach dem Muster [p] in die Takte [fromBar] bis [toBar]
  /// schreiben (Stimme 1 der Spur am Cursor), mit den Griffen der Akkorde,
  /// die dort stehen. Takte ohne Akkord bleiben, wie sie sind.
  void applyPattern(StrumPattern p, int fromBar, int toBar) {
    if (!stringed) return;
    _begin();
    final st = _track.staff;
    final voicings = <String, List<int>?>{};
    final steps = p.steps.split('');
    for (var bar = fromBar; bar <= toBar && bar < _score.masterBars.length; bar++) {
      final len = barLength(bar);
      final step = len.scale(1, steps.length);
      // Akkordwechsel in diesem Takt (Stelle → Name)
      final changes = <(Fraction, String)>[];
      var t = Fraction.zero;
      for (final b in beatsOf(bar)) {
        if (b.grace != GraceType.none) continue;
        final id = b.chordId;
        if (id != null && _track.chords[id] != null) changes.add((t, _track.chords[id]!.name));
        t = t + b.duration.length;
      }
      if (chordAt(bar, len) == null) continue;
      // Schritte zu Ereignissen zusammenfassen (− hält); bei einem
      // Akkordwechsel mitten im Ereignis wird geteilt und neu angeschlagen.
      final events = <(Fraction, Fraction, String)>[];
      for (var k = 0; k < steps.length; k++) {
        final c = steps[k];
        if (c == '-' && events.isNotEmpty) {
          final (s0, l, tok) = events.removeLast();
          events.add((s0, l + step, tok));
        } else {
          events.add((step.scale(k), step, c == '-' ? '.' : c));
        }
      }
      for (final (at, _) in changes) {
        for (var e = 0; e < events.length; e++) {
          final (s0, l, tok) = events[e];
          if (at > s0 && at < s0 + l) {
            events
              ..removeAt(e)
              ..insertAll(e, [(s0, at - s0, tok), (at, s0 + l - at, tok)]);
            break;
          }
        }
      }
      final out = <Beat>[];
      final usedChange = <int>{};
      for (final (onset, length, tok) in events) {
        final name = chordAt(bar, onset);
        final frets = name == null
            ? null
            : voicings.putIfAbsent(name, () => ChordLibrary.voicing(name, st.tuning, capo: st.capo));
        final played = <int>[
          if (frets != null)
            for (var s = 0; s < frets.length && s < st.stringCount; s++)
              if (frets[s] >= 0) s,
        ];
        List<int> strings;
        if (played.isEmpty) {
          strings = const [];
        } else {
          strings = switch (tok) {
            'D' => played,
            'U' => played.sublist(math.max(1, played.length - 4)),
            'B' => [played.first],
            'A' => [played.length > 1 ? played[1] : played.first],
            _ when int.tryParse(tok) != null => [
              played[math.max(played.length > 1 ? 1 : 0, played.length - int.parse(tok))],
            ],
            _ => const [],
          };
        }
        // Akkordsymbol an das Ereignis, in dem der Wechsel liegt
        int? chordId;
        for (var c = 0; c < changes.length; c++) {
          final (at, nm) = changes[c];
          if (!usedChange.contains(c) && at >= onset && at < onset + length) {
            usedChange.add(c);
            chordId = _chordId(nm);
            break;
          }
        }
        if (strings.isEmpty) {
          final rests = _restsAt(onset, length);
          if (chordId != null && rests.isNotEmpty) rests[0] = rests[0].copyWith(chordId: chordId);
          out.addAll(rests);
          continue;
        }
        final notes = [for (final s in strings) _fretNote(bar, s, frets![s])];
        final parts = durationsFor(length);
        for (var i = 0; i < parts.length; i++) {
          final tied = [
            for (final note in notes)
              note.copyWith(tieDestination: i > 0, tieOrigin: i < parts.length - 1, letRing: p.picked),
          ];
          out.add(
            Beat(
              duration: parts[i],
              notes: tied,
              chordId: i == 0 ? chordId : null,
              pickStroke: p.picked || i > 0 ? 0 : (tok == 'U' ? -1 : (tok == 'D' ? 1 : 0)),
            ),
          );
        }
      }
      final beats = beatsOf(bar);
      beats
        ..clear()
        ..addAll(out);
    }
    _done();
  }

  /// Liedtext in Silben: Wörter mit Leerzeichen, Silben mit `-` getrennt
  /// („Son-nen-schein“); `_` lässt eine Note aus (Silbe wird gehalten).
  static List<String> parseLyrics(String text) {
    final out = <String>[];
    for (final word in text.split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      if (word == '_') {
        out.add('_');
        continue;
      }
      final parts = word.split('-');
      for (var i = 0; i < parts.length; i++) {
        if (parts[i].isEmpty) continue;
        out.add(i < parts.length - 1 ? '${parts[i]}-' : parts[i]);
      }
    }
    return out;
  }

  /// Liedtext ab dem Cursor auf die Noten verteilen (eine Silbe pro Ton,
  /// übergebundene Töne und Pausen werden übersprungen). Gibt die Anzahl
  /// verteilter Silben zurück.
  int setLyricsText(String text, {int line = 0}) {
    final syl = parseLyrics(text);
    if (syl.isEmpty) return 0;
    _begin();
    var k = 0;
    var beat = cursor.beat;
    for (var bar = cursor.bar; bar < _score.masterBars.length && k < syl.length; bar++) {
      final beats = beatsOf(bar);
      for (; beat < beats.length && k < syl.length; beat++) {
        final b = beats[beat];
        if (b.isRest || b.grace != GraceType.none || b.notes.every((n) => n.tieDestination)) continue;
        final s = syl[k++];
        if (s == '_') continue;
        final lyrics = [...b.lyrics];
        while (lyrics.length <= line) {
          lyrics.add('');
        }
        lyrics[line] = s;
        beats[beat] = b.copyWith(lyrics: lyrics);
      }
      beat = 0;
    }
    _done();
    return k;
  }

  /// Formteile des Stücks: Name, erster und letzter Takt.
  List<(String, int, int)> get sections {
    final out = <(String, int, int)>[];
    final mbs = _score.masterBars;
    for (var i = 0; i < mbs.length; i++) {
      final s = mbs[i].section;
      if (s == null) continue;
      if (out.isNotEmpty) {
        final (n, a, _) = out.removeLast();
        out.add((n, a, i - 1));
      }
      out.add((s.label.isEmpty ? '?' : s.label, i, mbs.length - 1));
    }
    return out;
  }

  /// Die Takte [from] bis [to] (alle Spuren, mit Tempo) kopieren und vor
  /// dem Takt [at] einfügen. Der Cursor geht an den Anfang der Kopie.
  void copyBars(int from, int to, int at) {
    final n = _score.masterBars.length;
    if (from < 0 || to >= n || from > to || at < 0 || at > n) return;
    _begin();
    // Tiefe Kopie über das Dateiformat
    final copy = _restore(_snapshot());
    final count = to - from + 1;
    for (var k = 0; k < count; k++) {
      _score.masterBars.insert(at + k, copy.masterBars[from + k]);
      for (var ti = 0; ti < _score.tracks.length; ti++) {
        _score.tracks[ti].bars.insert(at + k, copy.tracks[ti].bars[from + k]);
      }
    }
    final old = [..._score.tempos];
    _score.tempos
      ..clear()
      ..addAll([
        for (final m in old) m.bar >= at && !(m.bar == 0 && at == 0) ? _tempoAt(m, m.bar + count) : m,
        for (final m in old)
          if (m.bar >= from && m.bar <= to) _tempoAt(m, at + m.bar - from),
      ])
      ..sort((a, b) => a.bar != b.bar ? a.bar.compareTo(b.bar) : a.position.compareTo(b.position));
    _shiftRampsInsert(at, count);
    _dropLayoutHints();
    cursor = EditCursor(bar: at, string: cursor.string);
    anchor = null;
    _done();
  }

  // ───────────────────────── Spuren ─────────────────────────

  static Track _copyTrack(Track t, {String? name, StaffDef? staff, int? program, int? instrumentKey, TrackMix? mix}) =>
      Track(
        name: name ?? t.name,
        shortName: t.shortName,
        staff: staff ?? t.staff,
        bars: t.bars,
        chords: t.chords,
        layoutHint: t.layoutHint,
        transposeSemitones: t.transposeSemitones,
        program: program ?? t.program,
        instrumentKey: instrumentKey ?? t.instrumentKey,
        mix: mix ?? t.mix,
      );

  /// Gesamtlautstärke (Masterspur, 0..1), wie das Mischpult ohne Rückgängig-Schritt.
  void setMasterVolume(double v) {
    final m = v.clamp(0.0, 1.0);
    if (m == _score.masterVolume) return;
    _score.masterVolume = m;
    revision++;
  }

  /// Hall beim Abspielen (0..1). Wie das Mischpult ohne Rückgängig-Schritt.
  void setReverb(double v) {
    final r = v.clamp(0.0, 1.0);
    if (r == _score.reverb) return;
    _score.reverb = r;
    revision++;
  }

  /// Mischpult der Spur [index]. Kein Schritt zum Rückgängigmachen, aber das
  /// Stück gilt als geändert (wird gespeichert).
  void setMix(int index, TrackMix mix) {
    if (index < 0 || index >= _score.tracks.length || _score.tracks[index].mix == mix) return;
    _score.tracks[index] = _copyTrack(_score.tracks[index], mix: mix);
    revision++;
  }

  /// Name und Klangfarbe (General-MIDI-Nummer) der Spur [index].
  void setTrackInfo(int index, {String? name, int? program, int? instrumentKey}) {
    if (index < 0 || index >= _score.tracks.length) return;
    _begin();
    _score.tracks[index] = _copyTrack(
      _score.tracks[index],
      name: name?.trim(),
      program: program,
      instrumentKey: instrumentKey,
    );
    _done();
  }

  /// Neue Stimmung (tiefste Saite zuerst, MIDI) und Kapo für die Spur am Cursor.
  ///
  /// [keepFrets]: Die Griffe (Saite und Bund) bleiben, die Töne klingen mit der
  /// neuen Stimmung anders. Sonst bleiben die Töne gleich und Saite und Bund
  /// werden neu bestimmt, wo es nötig ist.
  void setTuning(List<int> tuning, {int capo = 0, bool keepFrets = false}) {
    final t = _track;
    if (!t.staff.isStringed || tuning.isEmpty) return;
    _begin();
    final st = t.staff;
    _score.tracks[track] = _copyTrack(
      t,
      staff: StaffDef(
        tuning: List.of(tuning),
        capo: capo,
        fretCount: st.fretCount,
        showNotation: st.showNotation,
        showTab: st.showTab,
      ),
    );
    final max = st.fretCount;
    for (var b = 0; b < _track.bars.length; b++) {
      final fifths = _score.masterBars[b].key.fifths;
      for (final v in _track.bars[b].voices) {
        for (var i = 0; i < v.beats.length; i++) {
          final beat = v.beats[i];
          if (beat.isRest) continue;
          final taken = <int>{};
          final notes = <Note>[];
          for (final n in beat.notes) {
            var out = n;
            final s = n.string;
            if (keepFrets && s != null && n.fret != null && s < tuning.length) {
              final concert = Pitch.fromMidi(tuning[s] + capo + n.fret!, fifths: fifths);
              final written = _writtenFor(concert, fifths);
              out = n.copyWith(pitch: concert, written: written, clearWritten: written == concert);
            } else if (s != null) {
              final f = s < tuning.length ? n.pitch.midi - tuning[s] - capo : -1;
              if (f >= 0 && f <= max && !taken.contains(s)) {
                out = n.copyWith(fret: f);
              } else {
                final place = _place(n.pitch.midi, preferString: s.clamp(0, tuning.length - 1), taken: taken);
                if (place != null) out = n.copyWith(string: place.$1, fret: place.$2);
              }
            }
            if (out.string != null) taken.add(out.string!);
            notes.add(out);
          }
          v.beats[i] = beat.copyWith(notes: notes);
        }
      }
    }
    _done();
  }

  /// Neue, leere Spur am Ende; der Cursor wechselt dorthin.
  void addTrack(NewPieceKind kind) {
    _begin();
    final mbs = _score.masterBars;
    final (name, tuning, clef, transpose, program) = _kindDefaults(kind);
    _score.tracks.add(
      Track(
        name: name,
        staff: StaffDef(tuning: tuning, showTab: kind != NewPieceKind.guitarNotation && tuning.isNotEmpty),
        program: program,
        transposeSemitones: transpose,
        bars: [
          for (final mb in mbs) Bar(clef: clef, voices: [Voice(_rests(mb.time.length))]),
        ],
      ),
    );
    track = _score.tracks.length - 1;
    cursor = EditCursor(bar: cursor.bar);
    anchor = null;
    _done();
  }

  /// Spur [index] löschen (die letzte Spur bleibt immer).
  void removeTrack(int index) {
    if (_score.tracks.length <= 1 || index < 0 || index >= _score.tracks.length) return;
    _begin();
    _score.tracks.removeAt(index);
    _shiftPartLayouts(index);
    if (track >= _score.tracks.length || track > index) track = math.max(0, track - 1);
    anchor = null;
    _done();
  }

  /// Spur [removed] ist weg: das Layout ihrer Einzelstimme verschwindet, die der folgenden Spuren
  /// rücken eine Nummer nach vorne ('part3' → 'part2').
  void _shiftPartLayouts(int removed) {
    String? moved(String v) {
      final m = RegExp(r'^part(\d+)$').firstMatch(v);
      if (m == null) return v;
      final n = int.parse(m.group(1)!);
      if (n == removed) return null;
      return n > removed ? 'part${n - 1}' : v;
    }

    Map<String, T> remap<T>(Map<String, T> m) => {for (final e in m.entries) ?moved(e.key): e.value};
    final own = {for (final v in _score.ownLayouts) ?moved(v)};
    _score.ownLayouts
      ..clear()
      ..addAll(own);
    final head = remap(_score.viewNudges);
    _score.viewNudges
      ..clear()
      ..addAll(head);
    for (var i = 0; i < _score.masterBars.length; i++) {
      final mb = _score.masterBars[i];
      if (mb.viewBreaks.isEmpty && mb.viewNudges.isEmpty) continue;
      _score.masterBars[i] = mb.copyWith(viewBreaks: remap(mb.viewBreaks), viewNudges: remap(mb.viewNudges));
    }
  }

  static (String, List<int>, Clef, int, int) _kindDefaults(NewPieceKind kind) => switch (kind) {
    NewPieceKind.guitarTab ||
    NewPieceKind.guitarNotation => ('Gitarre', const [40, 45, 50, 55, 59, 64], Clef.treble8vb, 12, 25),
    NewPieceKind.bass => ('Bass', const [28, 33, 38, 43], Clef.bass, 12, 33),
    NewPieceKind.leadSheet => ('Melodie', const <int>[], Clef.treble, 0, 0),
    NewPieceKind.drums => ('Schlagzeug', const <int>[], Clef.neutral, 0, 0),
  };

  // ───────────────────────── Neues Stück ─────────────────────────

  /// Leeres Stück: [kind] bestimmt Instrument und Ansicht.
  static Score newScore({
    String title = '',
    String artist = '',
    NewPieceKind kind = NewPieceKind.guitarTab,
    TimeSignature time = const TimeSignature(4, 4),
    KeySignature key = const KeySignature(0),
    double tempo = 100,
    int bars = 16,
  }) {
    final n = math.max(1, bars);
    final (name, tuning, clef, transpose, program) = _kindDefaults(kind);
    final staff = StaffDef(tuning: tuning, showTab: kind != NewPieceKind.guitarNotation && tuning.isNotEmpty);
    return Score(
      info: ScoreInfo(title: title, artist: artist),
      tempos: [TempoMark(bar: 0, bpm: tempo)],
      masterBars: [for (var i = 0; i < n; i++) MasterBar(time: time, key: key)],
      tracks: [
        Track(
          name: name,
          staff: staff,
          program: program,
          transposeSemitones: transpose,
          bars: [
            for (var i = 0; i < n; i++) Bar(clef: clef, voices: [Voice(_rests(time.length))]),
          ],
        ),
      ],
    );
  }
}

/// Art eines neuen Stücks.
enum NewPieceKind { guitarTab, guitarNotation, bass, leadSheet, drums }
