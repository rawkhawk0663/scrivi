/// Aussehen der Texte auf dem Blatt: Grösse in Punkt, fett, kursiv, unterstrichen.
library;

/// Aussehen eines Textes. Was null ist, bleibt wie vorgegeben (bzw. wie bei der Textart).
class TextLook {
  const TextLook({this.pt, this.bold, this.italic, this.underline});

  /// Grösse in Punkt (1 pt = 0,3528 mm), unabhängig von der Notengrösse.
  final double? pt;
  final bool? bold, italic, underline;

  static const none = TextLook();

  bool get isEmpty => pt == null && bold == null && italic == null && underline == null;

  /// Diese Angaben über [base] (was hier fehlt, kommt von dort).
  TextLook over(TextLook? base) => base == null
      ? this
      : TextLook(
          pt: pt ?? base.pt,
          bold: bold ?? base.bold,
          italic: italic ?? base.italic,
          underline: underline ?? base.underline,
        );

  TextLook copyWith({
    double? pt,
    bool? bold,
    bool? italic,
    bool? underline,
    bool clearPt = false,
    bool clearBold = false,
    bool clearItalic = false,
    bool clearUnderline = false,
  }) => TextLook(
    pt: clearPt ? null : (pt ?? this.pt),
    bold: clearBold ? null : (bold ?? this.bold),
    italic: clearItalic ? null : (italic ?? this.italic),
    underline: clearUnderline ? null : (underline ?? this.underline),
  );

  @override
  bool operator ==(Object other) =>
      other is TextLook &&
      other.pt == pt &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline;

  @override
  int get hashCode => Object.hash(pt, bold, italic, underline);

  /// {"pt": 12, "b": true, "i": false, "u": true}: nur was gesetzt ist.
  Map<String, dynamic> toJson() => {
    if (pt != null) 'pt': (pt! * 10).roundToDouble() / 10,
    if (bold != null) 'b': bold,
    if (italic != null) 'i': italic,
    if (underline != null) 'u': underline,
  };

  static TextLook fromJson(Object? j) {
    if (j is! Map) return none;
    final pt = j['pt'];
    bool? flag(String k) => j[k] is bool ? j[k] as bool : null;
    return TextLook(
      pt: pt is num ? pt.toDouble().clamp(minPt, maxPt) : null,
      bold: flag('b'),
      italic: flag('i'),
      underline: flag('u'),
    );
  }

  static const minPt = 4.0, maxPt = 72.0;

  /// Millimeter pro Punkt.
  static const mmPerPt = 25.4 / 72;
}

/// Eine Textart auf dem Blatt mit ihrem Grundaussehen. [size] in Linienabständen (wird mit der
/// Notengrösse grösser), [scale] = Gruppe in `PageSetup.fontScales`, die bisher die Grösse bestimmt hat.
class TextKind {
  const TextKind(this.key, this.size, {this.bold = false, this.italic = false, this.scale});
  final String key;
  final double size;
  final bool bold, italic;
  final String? scale;
}

/// Alle Textarten, deren Aussehen man einstellen kann (Schlüssel wie in der Datei, nie übersetzen).
const textKinds = [
  TextKind('title', 3.2, bold: true, scale: 'title'),
  TextKind('subtitle', 1.8, scale: 'subtitle'),
  TextKind('artist', 1.5, scale: 'artist'),
  TextKind('album', 1.3, italic: true, scale: 'text'),
  TextKind('credits', 1.25, scale: 'text'),
  TextKind('tabber', 1.25, scale: 'text'),
  TextKind('instructions', 1.35, italic: true, scale: 'text'),
  TextKind('copyright', 1.0),
  TextKind('part', 1.6, bold: true, scale: 'text'),
  TextKind('trackNames', 1.35),
  TextKind('section', 1.45, bold: true),
  TextKind('tempo', 1.3),
  TextKind('chord', 1.6, bold: true, scale: 'chord'),
  TextKind('diagramName', 1.35, bold: true, scale: 'diagrams'),
  TextKind('lyrics', 1.4, scale: 'lyrics'),
  TextKind('text', 1.35, italic: true, scale: 'text'),
  TextKind('directions', 1.35, italic: true, scale: 'text'),
  TextKind('setup', 1.35, bold: true, scale: 'text'),
  TextKind('technique', 1.1, italic: true),
  TextKind('volta', 1.2),
  TextKind('tuning', 1.0),
  TextKind('barNumber', 1.0),
  TextKind('pageNumber', 1.0),
];

final _byKey = {for (final k in textKinds) k.key: k};

/// Textart zum Schlüssel (unbekannt: freier Text).
TextKind textKind(String key) => _byKey[key] ?? _byKey['text']!;

bool isTextKind(String key) => _byKey.containsKey(key);

/// Fertig ausgerechnetes Aussehen: Grösse in Linienabständen und Schnitt.
typedef TextStyleSp = ({double size, bool bold, bool italic, bool underline});
