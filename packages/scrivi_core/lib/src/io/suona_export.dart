import '../model/pitch.dart';
import '../model/score.dart';

/// Ein Lied für Suona (Noten lernen, gleiche Familie): Titel, Akkord pro Takt und die Töne der
/// Melodie (Format `scrivi-suona` v1). Suona übernimmt es im Lehrerbereich und lässt Kinder es in
/// der Akkord-Tour begleiten oder macht aus der Melodie einen Lehrplan.
class SuonaExport {
  SuonaExport._();

  /// Paket für die Spur [track]: [id] bleibt für dasselbe Stück gleich (Suona ersetzt es dann).
  static Map<String, dynamic> build(Score score, int track, {required String id}) {
    final t = score.tracks[track];
    final chords = <String?>[];
    final notes = <String>[];
    for (var b = 0; b < t.bars.length; b++) {
      final voices = t.bars[b].voices;
      final beats = voices.isEmpty ? const <Beat>[] : voices.first.beats;
      String? chord;
      for (final beat in beats) {
        final id = beat.chordId;
        final c = id == null ? null : t.chords[id];
        if (c != null && c.name.trim().isNotEmpty) {
          chord = c.name.trim();
          break;
        }
      }
      chords.add(chord);
      for (final beat in beats) {
        if (beat.isRest || beat.grace != GraceType.none || beat.slashed) continue;
        // Melodie = höchster Ton; gehaltene Töne zählen nicht nochmals
        final top = beat.notes
            .where((n) => !n.dead)
            .fold<Note?>(null, (a, n) => a == null || n.pitch.midi > a.pitch.midi ? n : a);
        if (top == null || top.tieDestination) continue;
        final k = keyOf(top.pitch);
        if (k != null) notes.add(k);
      }
    }
    return {
      'format': 'scrivi-suona',
      'version': 1,
      'id': id,
      'title': score.info.title.trim().isEmpty ? t.name : score.info.title.trim(),
      'chords': chords,
      'notes': notes,
      'sent': DateTime.now().toUtc().toIso8601String(),
    };
  }

  /// Ton als Schlüssel wie in Suona („E4“, „F#4“, „Bb3“; klingend). Doppelte Vorzeichen gibt es dort
  /// nicht (null), ebenso Töne ausserhalb des Gitarrenbereichs E2 … E6.
  static String? keyOf(Pitch p) {
    if (p.alter.abs() > 1 || p.midi < 40 || p.midi > 88) return null;
    const letters = ['C', 'D', 'E', 'F', 'G', 'A', 'B'];
    return '${letters[p.step]}${p.alter == 1 ? '#' : (p.alter == -1 ? 'b' : '')}${p.octave}';
  }
}
