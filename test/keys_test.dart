import 'package:flutter_test/flutter_test.dart';
import 'package:scrivi/app/key_bindings.dart';
import 'package:scrivi/features/score/tools.dart';

void main() {
  test('Jede Aktion der Belegungen gibt es in Scrivi', () {
    final ids = {...KeyBindings.commands.keys, for (final t in allTools) t.id};
    for (final pr in KeyBindings.presets) {
      for (final a in pr.bindings.keys) {
        expect(ids, contains(a), reason: '${pr.id}: $a');
      }
      for (final list in pr.bindings.values) {
        for (final s in list) {
          expect(KeyCombo.parse(s), isNotNull, reason: '${pr.id}: $s');
        }
      }
    }
  });

  test('Tasten lesen und schreiben', () {
    for (final s in ['Ctrl+Shift+S', 'Ctrl++', 'Num+', 'Alt+Shift+Up', 'Shift+H', 'Ctrl+[', '%', 'NumEnter']) {
      final c = KeyCombo.parse(s)!;
      expect(KeyCombo.parse(c.toString()), c, reason: s);
    }
    expect(KeyCombo.parse('Ctrl+Num+')!.key, 'Num+');
    // Zeichen brauchen je nach Tastatur Umschalt: es zählt dort nicht
    expect(const KeyCombo('%', shift: true), const KeyCombo('%'));
    expect(const KeyCombo('H', shift: true) == const KeyCombo('H'), isFalse);
  });

  test('Belegungen, eigene Tasten, Export und Import', () {
    final k = KeyBindings();
    expect(k.actionFor(KeyCombo.parse('L')!), 'tie');
    expect(k.actionFor(KeyCombo.parse('Ctrl+Z')!), 'undo');

    k.setPreset('tab');
    expect(k.actionFor(KeyCombo.parse('R')!), 'rest');
    expect(k.actionFor(KeyCombo.parse('H')!), 't-hammer');
    expect(k.actionFor(KeyCombo.parse('Ctrl+3')!), 'voice-3');
    // Was die Belegung nicht kennt, bleibt wie in Scrivi
    expect(k.actionFor(KeyCombo.parse('Ctrl+P')!), 'print');
    expect(k.combosOf('mic'), isEmpty);

    k.setPreset('noten');
    expect(k.actionFor(KeyCombo.parse('Num4')!), 'd-quarter');
    expect(k.actionFor(KeyCombo.parse('Ctrl+3')!), 'triplet');
    expect(k.actionFor(KeyCombo.parse('Shift+H')!), 'decresc');

    // Eigene Taste nimmt sie der bisherigen Aktion weg
    k.setCombos('slur', [KeyCombo.parse('Num4')!]);
    expect(k.actionFor(KeyCombo.parse('Num4')!), 'slur');
    expect(k.combosOf('d-quarter'), isEmpty);
    expect(k.hasCustom, isTrue);

    final back = KeyBindings.fromJson(k.toJson());
    expect(back.preset, 'noten');
    expect(back.actionFor(KeyCombo.parse('Num4')!), 'slur');
    expect(KeyBindings.looksLike(k.export()), isTrue);

    k.resetAction('slur');
    expect(k.actionFor(KeyCombo.parse('Num4')!), isNull);
    k.resetAction('d-quarter');
    expect(k.actionFor(KeyCombo.parse('Num4')!), 'd-quarter');
    final other = KeyBindings();
    other.adopt(back);
    expect(other.actionFor(KeyCombo.parse('Num4')!), 'slur');
  });
}
