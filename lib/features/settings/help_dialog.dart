import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/device_settings.dart';
import '../../app/l10n.dart';

/// Kurzanleitung: ein paar Seiten zum Durchblättern. Erscheint beim ersten Start und ist jederzeit
/// unter Einstellungen und im Menü „Datei“ zu finden.
Future<void> showHelpDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _HelpDialog());

/// Beim allerersten Start einmal zeigen (`einstellungen.json`: `hilfe_gezeigt`).
Future<void> showHelpOnFirstStart(BuildContext context, DeviceSettings settings) async {
  if (settings.helpShown) return;
  await settings.setHelpShown();
  if (context.mounted) await showHelpDialog(context);
}

class _HelpPage {
  const _HelpPage(this.icon, this.title, this.points);
  final IconData icon;
  final String title;
  final List<String> points;
}

List<_HelpPage> get _pages => [
  _HelpPage(Icons.waving_hand_outlined, tr('Willkommen bei Scrivi', 'Welcome to Scrivi'), [
    tr(
      'Scrivi schreibt Noten, Tabulatur und Partituren, spielt sie ab und druckt sie.',
      'Scrivi writes notation, tablature and full scores, plays them back and prints them.',
    ),
    tr(
      'Alles geht mit Stift, Finger, Maus und Tastatur. Langes Drücken ist wie ein Rechtsklick.',
      'Everything works with pen, finger, mouse and keyboard. A long press is like a right-click.',
    ),
    tr(
      'Diese Anleitung findest du jederzeit wieder unter Einstellungen und im Menü „Datei“.',
      'You can find this guide again any time in the settings and in the “File” menu.',
    ),
  ]),
  _HelpPage(Icons.library_music_outlined, tr('Stücke', 'Pieces'), [
    tr(
      '„Neues Stück“ beginnt mit einer Vorlage: Gitarre mit Tab, nur Noten, Bass, Leadsheet, Schlagzeug.',
      '“New piece” starts from a template: guitar with tab, notation only, bass, lead sheet, drums.',
    ),
    tr(
      '„Öffnen“ liest auch Guitar-Pro-Dateien, MusicXML und MIDI. Das Original bleibt unverändert.',
      '“Open” also reads Guitar Pro files, MusicXML and MIDI. The original stays untouched.',
    ),
    tr(
      'Scrivi sichert laufend. Mit Strg+S speicherst du das Stück als Datei, wo du willst.',
      'Scrivi saves as you go. Ctrl+S saves the piece as a file wherever you like.',
    ),
    tr(
      '„Arbeitsblatt“ macht Tonleitern, Akkordblätter und leere Notenblätter für den Unterricht.',
      '“Worksheet” makes scales, chord sheets and blank manuscript paper for lessons.',
    ),
    tr('Mehrere Stücke sind als Reiter gleichzeitig offen.', 'Several pieces can be open at once as tabs.'),
  ]),
  _HelpPage(Icons.edit_outlined, tr('Schreiben', 'Writing'), [
    tr(
      'Der Cursor ist immer da. Tippe eine Bundzahl oder A–G, mit ←/→ gehst du von Note zu Note.',
      'The cursor is always there. Type a fret number or A–G; ←/→ moves from note to note.',
    ),
    tr(
      'Unten setzt das Griffbrett (bzw. die Klaviatur) den Ton per Antippen. Mit dem Stift tippst du Noten direkt ins Notensystem; Kritzeln löscht.',
      'At the bottom, the fretboard (or the piano keyboard) places notes by tapping. With the pen you tap notes straight onto the staff; scribbling deletes.',
    ),
    tr(
      'Links stehen alle Werkzeuge, beim Cursor die wichtigsten. Strg+K sucht jedes Werkzeug.',
      'All tools are on the left, the most important ones next to the cursor. Ctrl+K finds any tool.',
    ),
    tr(
      'K Akkord, Y Liedtext, L Haltebogen, S Bindebogen, T Triole. Strg+Z macht rückgängig. Andere Tasten: Einstellungen → Tastenkürzel.',
      'K chord, Y lyrics, L tie, S slur, T triplet. Ctrl+Z undoes. Other keys: Settings → Keyboard shortcuts.',
    ),
    tr(
      'Vorspielen: Mit dem Mikrofon (Taste M) oder einem MIDI-Keyboard schreibt Scrivi mit, was du spielst.',
      'Play it in: with the microphone (M key) or a MIDI keyboard, Scrivi writes down what you play.',
    ),
  ]),
  _HelpPage(Icons.dashboard_customize_outlined, tr('Layout und Seite', 'Layout and page'), [
    tr(
      'Der Knopf „Layout“ oben: Titel, Akkorde, Texte, Bögen und Zeilen mit dem Finger oder der Maus verschieben.',
      'The “Layout” button at the top: move title, chords, text, slurs and lines with your finger or the mouse.',
    ),
    tr(
      'Im Layout blendet „Ausblenden“ (Taste H) ein Element aus: am Bildschirm grau, beim Drucken weg. Leere Takte: Werkzeug „Pausen ausblenden“.',
      'In layout mode, “Hide” (H key) hides an element: grey on screen, gone when printing. Empty bars: the “Hide rests” tool.',
    ),
    tr(
      'Im Layout ändern + und − am Zeilenende die Takte pro Zeile. Strg+A wählt alle Zeilen für den Zeilenabstand; beim Ziehen gehen die Zeilen gleich mit.',
      'In layout mode, + and − at the end of a line change the bars per line. Ctrl+A selects all lines for the line spacing; the lines follow as you drag.',
    ),
    tr(
      '„Seite einrichten“ (Menü „Datei“): Papier, Ränder, Notengrösse, Schriften und Notenzeichen klassisch oder Jazz – sofort auf dem Blatt.',
      '“Page setup” (“File” menu): paper, margins, note size, fonts and classic or jazz music symbols – straight on the sheet.',
    ),
    tr(
      '„Texte …“ (Menü „Datei“): jede Textart in Punkt, fett, kursiv, unterstrichen. Doppelklick auf einen Text ändert ihn direkt auf dem Blatt.',
      '“Text …” (“File” menu): every kind of text in points, bold, italic, underline. Double-click a text to change it right on the sheet.',
    ),
    tr(
      'Gruppe „Takt“: Auftakt, Schlüsselwechsel, rit., accel. und a tempo. In Einzelstimmen werden leere Takte zu Mehrtaktpausen.',
      '“Bar” group: pickup bar, clef change, rit., accel. and a tempo. In parts, empty bars become multi-bar rests.',
    ),
    tr(
      'Doppelklick auf ein Griffbild: Punkte, ○ und × antippen, Bund und Barré wählen.',
      'Double-click a chord diagram: tap dots, ○ and ×, choose the fret and barre.',
    ),
    tr(
      'Das Menü „Ansicht“ zeigt Seiten, Partitur oder eine endlose Zeile, Noten und/oder Tab und blendet Bereiche ein und aus.',
      'The “View” menu shows pages, full score or one endless line, notation and/or tab, and shows or hides areas.',
    ),
  ]),
  _HelpPage(Icons.play_circle_outline, tr('Abspielen', 'Playback'), [
    tr(
      'Die Leertaste spielt ab dem Cursor, mit allen Wiederholungen und Sprüngen. Eine Markierung läuft mit.',
      'The space bar plays from the cursor, with all repeats and jumps. A marker follows along.',
    ),
    tr(
      'Unten sind die Spuren das Mischpult: stumm, solo, links/rechts und Lautstärke pro Instrument.',
      'At the bottom, the tracks are the mixer: mute, solo, left/right and volume per instrument.',
    ),
    tr(
      'Tempo, Schleife, Einzähler und Metronom stellst du oben ein. Eigene Klänge (SF2) unter Einstellungen → Klänge.',
      'Set tempo, loop, count-in and metronome at the top. Your own sounds (SF2) under Settings → Sounds.',
    ),
  ]),
  _HelpPage(Icons.ios_share_outlined, tr('Weitergeben', 'Sharing'), [
    tr(
      'Exportieren (Strg+E): PDF, MusicXML, MIDI, Bild oder Tonspur. Drucken mit Strg+P.',
      'Export (Ctrl+E): PDF, MusicXML, MIDI, image or audio. Print with Ctrl+P.',
    ),
    tr(
      '„An Volti senden“ legt das Stück mit Klang in Volti. Jede Änderung geht von selbst mit; in Volti öffnet „In Scrivi bearbeiten“ es wieder hier.',
      '“Send to Volti” puts the piece with its sound into Volti. Every change follows by itself; in Volti, “Edit in Scrivi” opens it here again.',
    ),
    tr(
      '„An Suona senden“ gibt ein Lied an Suona: Die Kinder begleiten es in der Akkord-Tour.',
      '“Send to Suona” gives a song to Suona: children accompany it in the chord tour.',
    ),
    tr(
      'Neue Versionen installierst du unter Einstellungen → Über Scrivi.',
      'You install new versions under Settings → About Scrivi.',
    ),
  ]),
];

class _HelpDialog extends StatefulWidget {
  const _HelpDialog();

  @override
  State<_HelpDialog> createState() => _HelpDialogState();
}

class _HelpDialogState extends State<_HelpDialog> {
  final _pager = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _go(int i) => _pager.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = _page == _pages.length - 1;
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: (size.height - 32).clamp(300, 560)),
        child: Column(
          children: [
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                tooltip: tr('Schliessen', 'Close'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pager,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final page in _pages)
                    ListView(
                      padding: const EdgeInsets.fromLTRB(28, 0, 28, 8),
                      children: [
                        Icon(page.icon, size: 44, color: theme.colorScheme.primary),
                        const SizedBox(height: 12),
                        Text(page.title, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        for (final point in page.points)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Bullet(style: theme.textTheme.bodyLarge!, color: theme.colorScheme.primary),
                                Expanded(child: Text(point, style: theme.textTheme.bodyLarge)),
                              ],
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: _page == 0
                        ? null
                        : TextButton(onPressed: () => _go(_page - 1), child: Text(tr('Zurück', 'Back'))),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _pages.length; i++)
                          GestureDetector(
                            onTap: () => _go(i),
                            child: Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i == _page ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: FilledButton(
                      onPressed: last ? () => Navigator.pop(context) : () => _go(_page + 1),
                      child: Text(last ? tr('Los geht’s', 'Let’s go') : tr('Weiter', 'Next')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Aufzählungspunkt, genau auf die Mitte der Kleinbuchstaben der ersten
/// Zeile ausgerichtet (aus der Schrift berechnet, passt bei jeder Grösse).
class _Bullet extends StatelessWidget {
  const _Bullet({required this.style, required this.color});
  final TextStyle style;
  final Color color;

  static const _size = 6.0;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final tp = TextPainter(
      text: TextSpan(text: 'x', style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final baseline = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    tp.dispose();
    // Höhe der Kleinbuchstaben (bei Roboto gut die Hälfte der Schriftgrösse).
    final xHeight = scaler.scale(style.fontSize ?? 16) * 0.53;
    final middle = baseline - xHeight / 2;
    return Padding(
      padding: EdgeInsets.only(top: math.max(0, middle - _size / 2), right: 12),
      child: Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
