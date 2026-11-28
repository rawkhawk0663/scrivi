/// Notenzeichen aus Bravura: Umrisse, Ausdehnung und Ansatzpunkte, in
/// Linienabständen, y nach oben (wie in der Schrift).
library;

part 'glyphs.g.dart';
part 'glyphs_petaluma.g.dart';

class Pt {
  const Pt(this.x, this.y);
  final double x;
  final double y;

  @override
  String toString() => 'Pt($x, $y)';
}

class GlyphData {
  const GlyphData(this.codepoint, this.left, this.bottom, this.right, this.top, this.advance, this.anchors, this.path);

  final int codepoint;

  /// Ausdehnung (Tinte) um den Ursprung.
  final double left;
  final double bottom;
  final double right;
  final double top;
  final double advance;
  final Map<String, Pt> anchors;

  /// Umriss: 0 moveTo(x,y), 1 lineTo(x,y), 3 cubicTo(x1,y1,x2,y2,x,y), 4 close.
  final List<double> path;

  double get width => right - left;
  double get height => top - bottom;
}

class Glyphs {
  Glyphs._();

  static String get fontVersion => _fontVersion;

  /// Notenschrift während des Notensatzes ('bravura' oder 'petaluma'), siehe [withFont].
  static String font = 'bravura';

  /// Vorsilbe in der Zeichenliste für Zeichen aus Petaluma (so zeichnen App, PDF und SVG das richtige).
  static const petalumaPrefix = 'pet:';

  static GlyphData get(String name) {
    if (name.startsWith(petalumaPrefix)) {
      final n = name.substring(petalumaPrefix.length);
      return _petalumaGlyphData[n] ?? _bravura(n);
    }
    if (font == 'petaluma') {
      final g = _petalumaGlyphData[name];
      if (g != null) return g;
    }
    return _bravura(name);
  }

  static GlyphData _bravura(String name) {
    final g = _glyphData[name];
    if (g == null) throw ArgumentError('Unbekanntes Notenzeichen: $name');
    return g;
  }

  /// Name für die Zeichenliste: mit Vorsilbe, wenn gerade Petaluma gilt und das Zeichen dort vorhanden ist.
  static String named(String name) =>
      font == 'petaluma' && _petalumaGlyphData.containsKey(name) ? '$petalumaPrefix$name' : name;

  /// [run] mit der Notenschrift [f] ausführen (danach gilt wieder die vorige).
  static T withFont<T>(String f, T Function() run) {
    final old = font;
    font = f;
    try {
      return run();
    } finally {
      font = old;
    }
  }

  static String get petalumaVersion => _petalumaFontVersion;

  static bool has(String name) => _glyphData.containsKey(name);

  static Iterable<String> get names => _glyphData.keys;

  /// Grundwert aus der Schrift, z. B. `stemThickness`.
  static double engraving(String key, [double fallback = 0.13]) =>
      (font == 'petaluma' ? _petalumaEngravingDefaults[key] : null) ?? _engravingDefaults[key] ?? fallback;
}
