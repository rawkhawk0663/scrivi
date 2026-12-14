import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';

/// Eine Tastenkombination: Strg, Umschalt, Alt und eine Taste.
///
/// Die Taste ist ein Wort, das auf jedem Gerät gleich bleibt: ein Buchstabe ('A'), eine Ziffer der
/// oberen Reihe ('1'), ein Zeichen ('+', '.', '[') oder ein Name ('Left', 'Enter', 'Num4', 'F5').
/// So steht sie auch in der Datei (z. B. "Ctrl+Shift+S", "Num+", "Alt+Up").
@immutable
class KeyCombo {
  const KeyCombo(this.key, {this.ctrl = false, this.shift = false, this.alt = false});

  final String key;
  final bool ctrl;
  final bool shift;
  final bool alt;

  /// Zeichen wie '+', '%' oder '!' brauchen je nach Tastatur die Umschalttaste: Sie zählt dort nicht.
  bool get symbol => key.length == 1 && !RegExp(r'[A-Z0-9]').hasMatch(key);

  /// Vergleichsschlüssel (Umschalt bei Zeichen weggelassen).
  String get id => '${ctrl ? 'c' : ''}${alt ? 'a' : ''}${shift && !symbol ? 's' : ''}|$key';

  /// Wie in der Datei: "Ctrl+Shift+S".
  @override
  String toString() => [if (ctrl) 'Ctrl', if (alt) 'Alt', if (shift) 'Shift', key].join('+');

  /// Aus der Schreibweise der Datei; null, wenn sie nicht zu lesen ist.
  static KeyCombo? parse(String text) {
    var s = text.trim();
    var ctrl = false, shift = false, alt = false;
    while (true) {
      final l = s.toLowerCase();
      if (l.startsWith('ctrl+') && s.length > 5) {
        ctrl = true;
        s = s.substring(5);
      } else if (l.startsWith('shift+') && s.length > 6) {
        shift = true;
        s = s.substring(6);
      } else if (l.startsWith('alt+') && s.length > 4) {
        alt = true;
        s = s.substring(4);
      } else {
        break;
      }
    }
    if (s.isEmpty) return null;
    final named = _names.keys.firstWhere((n) => n.toLowerCase() == s.toLowerCase(), orElse: () => '');
    if (named.isNotEmpty) return KeyCombo(named, ctrl: ctrl, shift: shift, alt: alt);
    if (s.length == 1) return KeyCombo(s.toUpperCase(), ctrl: ctrl, shift: shift, alt: alt);
    return null;
  }

  /// Zur Anzeige, in der Sprache der App ("Strg+Umschalt+S", "Num 4", "←").
  String get label {
    final de = !L10n.isEnglish;
    final name = _names[key];
    final k = name == null ? key : (de ? name.$1 : name.$2);
    return [if (ctrl) de ? 'Strg' : 'Ctrl', if (alt) 'Alt', if (shift) de ? 'Umschalt' : 'Shift', k].join('+');
  }

  @override
  bool operator ==(Object other) => other is KeyCombo && other.id == id;

  @override
  int get hashCode => id.hashCode;

  /// Die Tastenkombination eines Tastendrucks (null bei reinen Umschalt-, Strg- oder Alt-Tasten).
  static KeyCombo? fromEvent(KeyEvent e) {
    final hw = HardwareKeyboard.instance;
    final token = keyToken(e);
    if (token == null) return null;
    return KeyCombo(
      token,
      ctrl: hw.isControlPressed || hw.isMetaPressed,
      shift: hw.isShiftPressed,
      alt: hw.isAltPressed,
    );
  }

  /// Das Wort für die gedrückte Taste.
  static String? keyToken(KeyEvent e) {
    final k = e.logicalKey;
    for (final entry in _logical.entries) {
      if (entry.value.contains(k)) return entry.key;
    }
    final ch = e.character;
    if (ch != null && ch.length == 1 && ch.codeUnitAt(0) > 0x20 && ch.codeUnitAt(0) != 0x7f) {
      final up = ch.toUpperCase();
      if (RegExp(r'[A-Z0-9]').hasMatch(up)) return up;
      // Zeichen, wie es auf dieser Tastatur entsteht (+ auf der deutschen Tastatur ohne Umschalt)
      return ch;
    }
    final label = k.keyLabel;
    if (label.length == 1) return label.toUpperCase();
    return null;
  }

  /// Benannte Tasten: Wort in der Datei → (deutsch, englisch).
  static const _names = <String, (String, String)>{
    'Left': ('←', '←'),
    'Right': ('→', '→'),
    'Up': ('↑', '↑'),
    'Down': ('↓', '↓'),
    'Enter': ('Eingabe', 'Enter'),
    'Esc': ('Esc', 'Esc'),
    'Tab': ('Tab', 'Tab'),
    'Space': ('Leertaste', 'Space'),
    'Delete': ('Entf', 'Delete'),
    'Backspace': ('Rücktaste', 'Backspace'),
    'Insert': ('Einfg', 'Insert'),
    'Home': ('Pos1', 'Home'),
    'End': ('Ende', 'End'),
    'PageUp': ('Bild↑', 'Page Up'),
    'PageDown': ('Bild↓', 'Page Down'),
    'Num0': ('Num 0', 'Num 0'),
    'Num1': ('Num 1', 'Num 1'),
    'Num2': ('Num 2', 'Num 2'),
    'Num3': ('Num 3', 'Num 3'),
    'Num4': ('Num 4', 'Num 4'),
    'Num5': ('Num 5', 'Num 5'),
    'Num6': ('Num 6', 'Num 6'),
    'Num7': ('Num 7', 'Num 7'),
    'Num8': ('Num 8', 'Num 8'),
    'Num9': ('Num 9', 'Num 9'),
    'Num+': ('Num +', 'Num +'),
    'Num-': ('Num −', 'Num −'),
    'Num*': ('Num *', 'Num *'),
    'Num/': ('Num /', 'Num /'),
    'Num.': ('Num ,', 'Num .'),
    'NumEnter': ('Num Eingabe', 'Num Enter'),
    'F1': ('F1', 'F1'),
    'F2': ('F2', 'F2'),
    'F3': ('F3', 'F3'),
    'F4': ('F4', 'F4'),
    'F5': ('F5', 'F5'),
    'F6': ('F6', 'F6'),
    'F7': ('F7', 'F7'),
    'F8': ('F8', 'F8'),
    'F9': ('F9', 'F9'),
    'F10': ('F10', 'F10'),
    'F11': ('F11', 'F11'),
    'F12': ('F12', 'F12'),
  };

  static final _logical = <String, Set<LogicalKeyboardKey>>{
    'Left': {LogicalKeyboardKey.arrowLeft},
    'Right': {LogicalKeyboardKey.arrowRight},
    'Up': {LogicalKeyboardKey.arrowUp},
    'Down': {LogicalKeyboardKey.arrowDown},
    'Enter': {LogicalKeyboardKey.enter},
    'Esc': {LogicalKeyboardKey.escape},
    'Tab': {LogicalKeyboardKey.tab},
    'Space': {LogicalKeyboardKey.space},
    'Delete': {LogicalKeyboardKey.delete},
    'Backspace': {LogicalKeyboardKey.backspace},
    'Insert': {LogicalKeyboardKey.insert},
    'Home': {LogicalKeyboardKey.home},
    'End': {LogicalKeyboardKey.end},
    'PageUp': {LogicalKeyboardKey.pageUp},
    'PageDown': {LogicalKeyboardKey.pageDown},
    'Num0': {LogicalKeyboardKey.numpad0},
    'Num1': {LogicalKeyboardKey.numpad1},
    'Num2': {LogicalKeyboardKey.numpad2},
    'Num3': {LogicalKeyboardKey.numpad3},
    'Num4': {LogicalKeyboardKey.numpad4},
    'Num5': {LogicalKeyboardKey.numpad5},
    'Num6': {LogicalKeyboardKey.numpad6},
    'Num7': {LogicalKeyboardKey.numpad7},
    'Num8': {LogicalKeyboardKey.numpad8},
    'Num9': {LogicalKeyboardKey.numpad9},
    'Num+': {LogicalKeyboardKey.numpadAdd},
    'Num-': {LogicalKeyboardKey.numpadSubtract},
    'Num*': {LogicalKeyboardKey.numpadMultiply},
    'Num/': {LogicalKeyboardKey.numpadDivide},
    'Num.': {LogicalKeyboardKey.numpadDecimal, LogicalKeyboardKey.numpadComma},
    'NumEnter': {LogicalKeyboardKey.numpadEnter},
    'F1': {LogicalKeyboardKey.f1},
    'F2': {LogicalKeyboardKey.f2},
    'F3': {LogicalKeyboardKey.f3},
    'F4': {LogicalKeyboardKey.f4},
    'F5': {LogicalKeyboardKey.f5},
    'F6': {LogicalKeyboardKey.f6},
    'F7': {LogicalKeyboardKey.f7},
    'F8': {LogicalKeyboardKey.f8},
    'F9': {LogicalKeyboardKey.f9},
    'F10': {LogicalKeyboardKey.f10},
    'F11': {LogicalKeyboardKey.f11},
    'F12': {LogicalKeyboardKey.f12},
  };
}

/// Eine fertige Belegung zum Auswählen: Aktion → Tasten.
class KeyPreset {
  const KeyPreset(this.id, this.de, this.en, this.bindings);

  /// Kennung in der Datei (nie übersetzen).
  final String id;
  final String de;
  final String en;
  final Map<String, List<String>> bindings;

  String get name => tr(de, en);
}

/// Die geltende Tastenbelegung: eine fertige Belegung plus eigene Änderungen (pro Aktion).
///
/// Aktionen heissen wie die Werkzeuge (`ToolDef.id`) oder wie die Befehle in [commandIds].
/// Ziffern der oberen Reihe (Bundzahlen) und die Buchstaben A–H (Noten) wirken, solange sie
/// keiner Aktion gehören.
class KeyBindings extends ChangeNotifier {
  KeyBindings({String preset = 'scrivi', Map<String, List<KeyCombo>>? custom})
    : _preset = presetById(preset).id,
      _custom = {...?custom} {
    _rebuild();
  }

  /// Für die ganze App (gesetzt beim Start aus den Geräte-Einstellungen).
  static KeyBindings instance = KeyBindings();

  String _preset;
  final Map<String, List<KeyCombo>> _custom;

  /// Gewählte fertige Belegung.
  String get preset => _preset;

  /// Eigene Änderungen (Aktion → Tasten; leere Liste = keine Taste).
  Map<String, List<KeyCombo>> get custom => Map.unmodifiable(_custom);

  final _byAction = <String, List<KeyCombo>>{};
  final _byCombo = <String, String>{};

  /// Tasten einer Aktion.
  List<KeyCombo> combosOf(String action) => _byAction[action] ?? const [];

  /// Erste Taste einer Aktion zur Anzeige (z. B. im Hinweis eines Werkzeugs).
  String? labelOf(String action) {
    final c = combosOf(action);
    return c.isEmpty ? null : c.map((k) => k.label).join(' / ');
  }

  /// Hat die Belegung diese Aktion überhaupt (auch ohne Taste)?
  bool knows(String action) => _byAction.containsKey(action);

  /// Aktion für eine Tastenkombination.
  String? actionFor(KeyCombo c) => _byCombo[c.id];

  /// Welche Aktion hat diese Taste schon (ausser [except])?
  String? owner(KeyCombo c, {String? except}) {
    final a = _byCombo[c.id];
    return a == except ? null : a;
  }

  void setPreset(String id) {
    _preset = presetById(id).id;
    _rebuild();
    notifyListeners();
  }

  /// Tasten einer Aktion ändern. Wer dieselbe Taste schon hatte, verliert sie.
  void setCombos(String action, List<KeyCombo> combos) {
    for (final c in combos) {
      final other = owner(c, except: action);
      if (other != null) _custom[other] = combosOf(other).where((k) => k != c).toList();
    }
    _custom[action] = combos;
    _rebuild();
    notifyListeners();
  }

  /// Eine Aktion zurück auf die gewählte fertige Belegung.
  void resetAction(String action) {
    _custom.remove(action);
    _rebuild();
    notifyListeners();
  }

  /// Alle eigenen Änderungen weg.
  void resetAll() {
    _custom.clear();
    _rebuild();
    notifyListeners();
  }

  bool get hasCustom => _custom.isNotEmpty;

  void _rebuild() {
    _byAction.clear();
    _byCombo.clear();
    // Zuerst die Grundbelegung, darüber die gewählte (sie nimmt ihre Tasten den übrigen weg),
    // zuoberst die eigenen Änderungen.
    final layers = <Map<String, List<KeyCombo>>>[
      _parse(scriviPreset.bindings),
      if (_preset != scriviPreset.id) _parse(presetById(_preset).bindings),
      _custom,
    ];
    for (final layer in layers) {
      for (final e in layer.entries) {
        for (final c in e.value) {
          final old = _byCombo[c.id];
          if (old != null && old != e.key) _byAction[old]?.remove(c);
        }
        _byAction[e.key] = [...e.value];
        for (final c in e.value) {
          _byCombo[c.id] = e.key;
        }
      }
    }
    // Ohne Taste: aus der Suche nach der Taste nehmen (Rest stimmt schon)
    _byCombo.removeWhere((id, a) => !(_byAction[a] ?? const []).any((c) => c.id == id));
  }

  static Map<String, List<KeyCombo>> _parse(Map<String, List<String>> m) => {
    for (final e in m.entries) e.key: [for (final s in e.value) ?KeyCombo.parse(s)],
  };

  // ───────────────────────── Datei ─────────────────────────

  /// Für `einstellungen.json` und den Export (Format `scrivi-tasten` v1).
  Map<String, dynamic> toJson() => {
    'format': 'scrivi-tasten',
    'version': 1,
    'basis': _preset,
    'eigene': {
      for (final e in _custom.entries) e.key: [for (final c in e.value) c.toString()],
    },
  };

  /// Gelesen aus [j] (unbekannte Aktionen und Tasten werden übergangen).
  static KeyBindings fromJson(Object? j) {
    if (j is! Map) return KeyBindings();
    final custom = <String, List<KeyCombo>>{};
    final own = j['eigene'];
    if (own is Map) {
      for (final e in own.entries) {
        final list = e.value;
        if (list is! List) continue;
        custom['${e.key}'] = [
          for (final s in list)
            if (s is String) ?KeyCombo.parse(s),
        ];
      }
    }
    return KeyBindings(preset: j['basis'] is String ? j['basis'] as String : 'scrivi', custom: custom);
  }

  /// Alles von [other] übernehmen (Import).
  void adopt(KeyBindings other) {
    _preset = other._preset;
    _custom
      ..clear()
      ..addAll(other._custom);
    _rebuild();
    notifyListeners();
  }

  /// Datei zum Weitergeben.
  String export() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Ist [text] eine Datei mit Tastenkürzeln?
  static bool looksLike(String text) {
    try {
      final j = jsonDecode(text);
      return j is Map && j['format'] == 'scrivi-tasten';
    } catch (_) {
      return false;
    }
  }

  // ───────────────────────── Belegungen ─────────────────────────

  static KeyPreset presetById(String id) => presets.firstWhere((p) => p.id == id, orElse: () => scriviPreset);

  static const presets = [scriviPreset, notationPreset, tabPreset];

  /// Befehle ohne eigenes Werkzeug (Name deutsch, englisch, Gruppe).
  static const commands = <String, (String, String, String)>{
    'open': ('Öffnen …', 'Open …', 'file'),
    'close': ('Schliessen', 'Close', 'file'),
    'next-tab': ('Nächster Reiter', 'Next tab', 'file'),
    'prev-tab': ('Voriger Reiter', 'Previous tab', 'file'),
    'search': ('Werkzeug suchen', 'Find tool', 'file'),
    'undo': ('Rückgängig', 'Undo', 'edit'),
    'redo': ('Wiederholen', 'Redo', 'edit'),
    'select-all': ('Alles auswählen', 'Select all', 'edit'),
    'zoom-in': ('Grösser', 'Zoom in', 'view'),
    'zoom-out': ('Kleiner', 'Zoom out', 'view'),
    'zoom-reset': ('Ganze Seite', 'Whole page', 'view'),
    'play': ('Abspielen / Anhalten', 'Play / stop', 'play'),
    'play-start': ('Von Anfang abspielen', 'Play from the start', 'play'),
    'go-start': ('Zum Anfang', 'To the start', 'play'),
    'prev-beat': ('Voriger Schlag (mit Umschalt: auswählen)', 'Previous beat (with Shift: select)', 'move'),
    'next-beat': ('Nächster Schlag (mit Umschalt: auswählen)', 'Next beat (with Shift: select)', 'move'),
    'prev-bar': ('Voriger Takt (mit Umschalt: auswählen)', 'Previous bar (with Shift: select)', 'move'),
    'next-bar': ('Nächster Takt (mit Umschalt: auswählen)', 'Next bar (with Shift: select)', 'move'),
    'string-up': ('Saite höher', 'String up', 'move'),
    'string-down': ('Saite tiefer', 'String down', 'move'),
    'shorter': ('Kürzerer Notenwert', 'Shorter note value', 'notes'),
    'longer': ('Längerer Notenwert', 'Longer note value', 'notes'),
    'octave-up': ('Oktave höher', 'Octave up', 'notes'),
    'octave-down': ('Oktave tiefer', 'Octave down', 'notes'),
  };

  /// Aktionen, bei denen Umschalt die Auswahl erweitert.
  static const selecting = {'prev-beat', 'next-beat', 'prev-bar', 'next-bar'};

  /// Grundbelegung von Scrivi.
  static const scriviPreset = KeyPreset('scrivi', 'Scrivi', 'Scrivi', {
    'undo': ['Ctrl+Z'],
    'redo': ['Ctrl+Y', 'Ctrl+Shift+Z'],
    'copy': ['Ctrl+C'],
    'cut': ['Ctrl+X'],
    'paste': ['Ctrl+V'],
    'select-all': ['Ctrl+A'],
    'save': ['Ctrl+S'],
    'save-as': ['Ctrl+Shift+S'],
    'open': ['Ctrl+O'],
    'open-another': ['Ctrl+N'],
    'close': ['Ctrl+W'],
    'next-tab': ['Ctrl+Tab'],
    'prev-tab': ['Ctrl+Shift+Tab'],
    'export': ['Ctrl+E'],
    'print': ['Ctrl+P'],
    'search': ['Ctrl+K', 'Ctrl+F'],
    'zoom-in': ['Ctrl++', 'Ctrl+=', 'Ctrl+Num+'],
    'zoom-out': ['Ctrl+-', 'Ctrl+Num-'],
    'zoom-reset': ['Ctrl+0', 'Ctrl+Num0'],
    'play': ['Space'],
    'prev-beat': ['Left'],
    'next-beat': ['Right'],
    'prev-bar': ['Ctrl+Left'],
    'next-bar': ['Ctrl+Right'],
    'string-up': ['Up'],
    'string-down': ['Down'],
    'up': ['Shift+Up'],
    'down': ['Shift+Down'],
    'rest': ['Delete', 'Backspace'],
    'shorter': ['+', 'Num+'],
    'longer': ['-', 'Num-'],
    'dot': ['.', 'Num.'],
    'triplet': ['T'],
    'tie': ['L'],
    'slur': ['S'],
    'chord': ['K'],
    'lyrics': ['Y'],
    'mic': ['M'],
    'voice-1': ['Alt+1'],
    'voice-2': ['Alt+2'],
    'voice-3': ['Alt+3'],
    'voice-4': ['Alt+4'],
  });

  /// Belegung für Noten (Ziffernblock für Notenwerte, Vorzeichen und Artikulation; Buchstaben für Töne).
  static const notationPreset = KeyPreset('noten', 'Sibelius', 'Sibelius', {
    'd-thirtySecond': ['Num1'],
    'd-sixteenth': ['Num2'],
    'd-eighth': ['Num3'],
    'd-quarter': ['Num4'],
    'd-half': ['Num5'],
    'd-whole': ['Num6'],
    'rest': ['Num0', 'Delete', 'Backspace'],
    'dot': ['Num.', '.'],
    'tie': ['NumEnter'],
    'acc-natural': ['Num7'],
    'acc-sharp': ['Num8'],
    'acc-flat': ['Num9'],
    't-accent': ['Num/'],
    't-staccato': ['Num*'],
    't-tenuto': ['Num-'],
    'triplet': ['Ctrl+3'],
    'tuplet-5': ['Ctrl+5'],
    'tuplet-6': ['Ctrl+6'],
    'tuplet-7': ['Ctrl+7'],
    'slur': ['S'],
    'cresc': ['H'],
    'decresc': ['Shift+H'],
    'time': ['T'],
    'key': ['K'],
    't-bend': ['J'],
    'track-add': ['I'],
    'play': ['Space', 'P'],
    'go-start': ['Ctrl+['],
    'chord': ['Ctrl+K'],
    'lyrics': ['Ctrl+L'],
    'text': ['Ctrl+T', 'Ctrl+E'],
    'tempo': ['Ctrl+Alt+T'],
    'section': ['Ctrl+R'],
    'bar-after': ['Ctrl+B'],
    'bar-before': ['Ctrl+Shift+B'],
    'bar-delete': ['Ctrl+Backspace'],
    'hide-rests': ['Ctrl+Shift+H'],
    'break-page': ['Ctrl+Enter'],
    'up': ['Shift+PageUp'],
    'down': ['Shift+PageDown'],
    'octave-up': ['Ctrl+Up'],
    'octave-down': ['Ctrl+Down'],
    'search': ['Ctrl+F'],
    'zoom-reset': ['Ctrl+0'],
    'undo': ['Ctrl+Z'],
    'redo': ['Ctrl+Y'],
    'voice-1': ['Alt+1'],
    'voice-2': ['Alt+2'],
    'voice-3': ['Alt+3'],
    'voice-4': ['Alt+4'],
    'shorter': [],
    'longer': [],
    'mic': [],
  });

  /// Belegung für Tabulatur (Buchstaben für Spieltechniken, Ziffern für Bünde).
  static const tabPreset = KeyPreset('tab', 'Guitar Pro 7', 'Guitar Pro 7', {
    'shorter': ['+', 'Num+'],
    'longer': ['-', 'Num-'],
    'dot': ['.'],
    'double-dot': ['Ctrl+.'],
    'triplet': ['/'],
    'rest': ['R', 'Delete', 'Backspace'],
    'tie': ['L'],
    'chord': ['A'],
    'text': ['T'],
    'slur': ['Shift+H'],
    't-hammer': ['H'],
    't-slide': ['S'],
    't-shiftSlide': ['Alt+S'],
    't-bend': ['B'],
    't-vibrato': ['V'],
    't-wideVibrato': ['Alt+V'],
    't-palmMute': ['P'],
    't-letRing': ['I'],
    't-dead': ['X'],
    't-ghost': ['O'],
    't-harmonic': ['Y'],
    't-artificialHarmonic': ['Alt+Y'],
    't-tapping': [')'],
    't-accent': [';'],
    't-marcato': [':'],
    't-staccato': ['!'],
    't-tenuto': ['_'],
    'grace': ['G'],
    'fermata': ['F'],
    'fade-1': ['<'],
    'fade-2': ['>'],
    'repeat-start': ['['],
    'repeat-end': [']'],
    'simile-1': ['%'],
    'section': ['Shift+Insert'],
    'time': ['Ctrl+T'],
    'key': ['Ctrl+K'],
    'bar-before': ['Ctrl+Insert'],
    'bar-delete': ['Ctrl+Delete'],
    'acc-flat': ['Ctrl+7'],
    'acc-natural': ['Ctrl+8'],
    'acc-sharp': ['Ctrl+0', 'Ctrl+9'],
    'acc-dflat': ['Ctrl+Alt+7'],
    'acc-dsharp': ['Ctrl+Alt+9'],
    'up': ['Alt+Shift+Up'],
    'down': ['Alt+Shift+Down'],
    'voice-1': ['Ctrl+1'],
    'voice-2': ['Ctrl+2'],
    'voice-3': ['Ctrl+3'],
    'voice-4': ['Ctrl+4'],
    'undo': ['Ctrl+Z'],
    'redo': ['Ctrl+Y', 'Ctrl+Shift+Z'],
    'play': ['Space'],
    'play-start': ['Ctrl+Space'],
    'go-start': ['Ctrl+Home'],
    'prev-bar': ['Ctrl+Left'],
    'next-bar': ['Ctrl+Right'],
    'zoom-in': ['Ctrl++', 'Ctrl+='],
    'zoom-out': ['Ctrl+-'],
    'lyrics': [],
    'mic': [],
  });
}
