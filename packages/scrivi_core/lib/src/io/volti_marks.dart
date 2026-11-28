import 'dart:math' as math;

import '../playback/plan.dart';
import '../render/display.dart';

/// Mitlaufende Markierung für Volti: wann welcher Takt wo auf welcher Seite steht.
///
/// Pro gespieltem Takt (Wiederholungen ausgerollt) ein Eintrag `[Beginn s, Ende s, Seite, x, y, b, h]`,
/// Seite ab 0, Lage relativ zur Seite (0..1). Volti zeigt beim Abspielen der Tonspur den Takt an
/// und blättert mit.
class VoltiMarks {
  VoltiMarks._();

  static List<List<num>> build(List<PageDisplay> pages, PlaybackPlan plan) {
    // Wo steht jeder Takt? (In der Partitur: alle Spuren der Zeile zusammen)
    final where = <int, (int, double, double, double, double)>{};
    for (var i = 0; i < pages.length; i++) {
      final pg = pages[i];
      for (final s in pg.systems) {
        for (final b in s.bars) {
          final old = where[b.bar];
          if (old == null || old.$1 != i) {
            where[b.bar] = (i, b.x0, s.top, b.x1, s.bottom);
          } else {
            where[b.bar] = (
              i,
              math.min(old.$2, b.x0),
              math.min(old.$3, s.top),
              math.max(old.$4, b.x1),
              math.max(old.$5, s.bottom),
            );
          }
        }
      }
    }
    double r(double v) => (v * 10000).roundToDouble() / 10000;
    final out = <List<num>>[];
    for (final pb in plan.bars) {
      final w = where[pb.bar];
      if (w == null) continue;
      final pg = pages[w.$1];
      out.add([
        r(pb.start),
        r(pb.end),
        w.$1,
        r(w.$2 / pg.width),
        r(w.$3 / pg.height),
        r((w.$4 - w.$2) / pg.width),
        r((w.$5 - w.$3) / pg.height),
      ]);
    }
    return out;
  }
}
