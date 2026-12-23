# Scrivi – Bauplan

Stand: 26. November 2026 · Name: **Scrivi** (ital. „schreib!“) · Etappen 0 bis 5 fertig

Scrivi ist ein Notenschreibprogramm für Noten, Tabulatur und Partituren. Es läuft mit Flutter
auf Windows und Android, später vielleicht auch auf macOS und iPadOS. Es gehört zur gleichen
Familie wie Volti (Noten lesen), Suona (Noten lernen) und Conti (Buchhaltung).

---

## 1. Was Scrivi können soll, und was nicht

### Ziel
Ein Programm, mit dem ein Berufsmusiker und Gitarrenlehrer im Alltag alles schreibt, was er
braucht:

- **Gitarre:** Noten und Tabulatur gekoppelt, Griffbilder, Rhythmus-Schreibweise (Slashes),
  Spieltechniken (Bending, Slide, Hammer-on, Pull-off, Vibrato, Flageolett, Palm Mute,
  Let ring, Tapping), beliebige Stimmungen und Kapo, 6-, 7- und 8-saitige Gitarre, Bass.
- **Leadsheets:** Melodie, Akkordsymbole, Liedtext, Formteile (Intro, Strophe, Refrain),
  Wiederholungen, Häuser, Segno und Coda.
- **Partituren:** mehrere Instrumente, Klammern, Stimmen-Auszüge, Transposition für
  transponierende Instrumente, Dynamik, Artikulation, Bögen, Liedtext.
- **Abspielen:** Klang für alle Instrumente, mitlaufende Markierung, Tempo, Schleife,
  Einzähler, Metronom, Lautstärke und Stumm/Solo pro Spur.
- **Unterrichtsmaterial:** Übungsblätter, Tonleitern und Griffbrett-Diagramme schnell erstellt.
- **Austausch:** vorhandene Dateien einlesen (MusicXML, Guitar-Pro-Dateien, MIDI), schöne PDFs
  ausgeben, direkt an Volti weitergeben.

### Ehrliche Grenzen
- **Notensatz auf Verlagsniveau für grosse Orchesterpartituren** ist eine Arbeit von
  Jahrzehnten. Scrivi soll für Band, Ensemble, Unterricht und Leadsheets sehr gut aussehen.
  Eine Sinfonie mit 30 Systemen wird lange Zeit Handarbeit brauchen.
- **Die bisherigen Dateien aus dem Partitur-Programm (`.sib`)** sind ein geschlossenes,
  nicht beschriebenes Format. Scrivi kann sie nicht direkt öffnen. Der Weg führt über
  **MusicXML**: Im alten Programm alle Stücke als MusicXML speichern (es gibt dort eine
  Stapel-Umwandlung für ganze Ordner), dann in Scrivi einlesen. Das machen wir einmal
  gemeinsam, bevor das Abo ausläuft.
- **Guitar-Pro-Dateien** (`.gp`, `.gpx`, `.gp5`, `.gp4`, `.gp3`) sind gut erforscht, das
  Einlesen ist machbar. Kleinigkeiten (besondere Effekte, Klangeinstellungen) gehen dabei
  eventuell verloren. Der Klang wird nicht derselbe sein.
- **Handschrift mit dem Stift erkennen** (Noten von Hand schreiben, Scrivi setzt sie) ist
  sehr schwierig. Das steht ganz am Schluss und nur als „vielleicht“.
- **iPad:** Ohne EU-Mitgliedschaft der Schweiz gibt es dort nur den App Store. Das braucht
  ein Apple-Entwicklerkonto (jährliche Gebühr) und die Prüfung durch Apple.

---

## 2. Grundsätze (wie bei Volti, Suona und Conti)

1. **Kein Konto, keine Daten sammeln, keine Werbung, funktioniert ohne Internet.**
   Internet nur für Updates (kein Dropbox-Abgleich: Stücke sind lokale Dateien, der Besitzer sichert sie selbst).
2. **Deutsch und Englisch**, jeder sichtbare Text als `tr('Deutsch', 'English')`,
   Schweizer Schreibweise („ss“), Englisch britisch.
3. **GPL-3.0**, alles öffentlich. Neue Pakete, Schriften und Klänge müssen zur GPL passen.
4. **Gleiche Gestaltung wie die Familie:** Material 3, Markenverlauf, hell und dunkel,
   Fenster ohne Titelleiste mit drei runden Knöpfen, Leiste links.
5. **Bedienbar mit Stift, Finger, Maus und Tastatur.** Hauptgerät ist das Surface mit Stift.
6. **Nie Daten verlieren:** automatisches Speichern, tägliche Sicherungen, Versionsverlauf
   pro Stück, Einspielen löscht nie etwas.
7. **Alte Dateien bleiben lesbar.** Jedes eigene Format hat eine Versionsnummer.
8. **Flüssig auf dem Surface:** Messen statt raten (Lehren aus Volti: fertige Teile als Bild
   zwischenspeichern, keine Schatten und Durchsichtigkeit beim Bearbeiten).
9. **Builds über GitHub Actions:** jeder Push auf `main` ergibt `Scrivi-Setup.exe`,
   `Scrivi-Windows.zip` und `Scrivi-Android.apk`, Updates in der App und über Obtainium.

---

## 3. Aufbau der Technik

Scrivi besteht aus zwei Teilen:

```
packages/scrivi_core/      Reines Dart, ohne Flutter (schnell testbar, auch für Volti/Suona nutzbar)
  model/                   Das Notenmodell (Stück, Instrumente, Takte, Noten …)
  edit/                    Bearbeitungsbefehle mit Rückgängig (jede Änderung ist ein Befehl)
  layout/                  Notensatz: rechnet aus dem Modell Seiten, Systeme und Zeichen-Positionen
  render/                  „Zeichenliste“ (Linien, Zeichen, Bögen) – unabhängig von Bildschirm oder PDF
  playback/                Aus dem Modell eine Abspiel-Liste (wann klingt welcher Ton wie lange)
  io/                      Einlesen und Ausgeben: scrivi, MusicXML, Guitar Pro, MIDI
  music/                   Tonhöhen, Intervalle, Tonarten, Akkordnamen, Stimmungen

lib/                       Die Flutter-App
  app/                     Theme, l10n, Updater, Fehlerprotokoll, Fensterknöpfe (wie in der Familie)
  core/                    Bibliothek, Sync, Sicherungen, Einstellungen, Klang-Technik
  features/
    library/               Bibliothek mit Ordnern, Suche, Vorschaubildern
    editor/                Notenansicht mit Eingabe, Paletten, Inspektor
    playback/              Mischpult, Transport, mitlaufende Markierung
    export/                PDF, Bilder, Audio, an Volti senden
    settings/
```

**Warum so getrennt?** Der Notensatz ist das Herz und der schwierigste Teil. Ohne Flutter lässt
er sich mit tausenden automatischen Tests prüfen, und Volti oder Suona können ihn später
mitbenutzen (z. B. Volti zeigt Scrivi-Stücke mit mitlaufender Markierung).

### Notenschrift
- **Bravura** (SMuFL, OFL), dieselbe Schrift wie in Volti und Suona. Später zusätzlich
  **Petaluma** (handschriftlicher Jazz-Look für Leadsheets) und **Leland**, alle OFL.
- Ein Werkzeug (`tool/make_glyphs.py`) holt die Umrisse der benötigten Zeichen aus der Schrift
  und legt sie als Vektordaten ab. So sehen Bildschirm und PDF garantiert gleich aus, und das
  PDF wird gestochen scharf.

### Darstellung
- Gezeichnet wird über `CustomPainter` aus der Zeichenliste. Jedes System wird als Bild
  zwischengespeichert; bei einer Änderung wird nur das betroffene System neu gesetzt.
- Ansichten: **Seitenansicht** (wie gedruckt) und **Endlos-Ansicht** (ein langes Band, gut
  zum Schreiben und auf dem Handy).

### Klang
- **Entscheid (27. November 2026):** Klänge fest mitliefern (funktioniert ohne Internet).
  Gitarren und Bass von FreePats (CC0 bzw. GPL mit Ausnahme), alle übrigen Instrumente und
  Schlagzeug aus FluidR3/MuseScore General (MIT). GeneralUser GS nicht (Herkunft der Klänge
  unsicher).
- **Stand (27. November 2026):** umgesetzt. Klangsammlung `assets/sounds/scrivi.sf2` (38 Klänge,
  etwa 65 MB) mit `tool/make_sounds.py`; Scrivi liest SF2 selbst und spielt die Samples mit
  Bendings, Slides, Vibrato, Palm Mute, Hüllkurven und Schleifen. Ohne die Datei klingen die
  gerechneten Töne wie bisher. Hall, Stereo und eigene Klangsammlungen (SF2, über der mitgelieferten) ✅.
- **Erste Stufe:** Das Stück wird im Hintergrund in eine Tonspur umgerechnet und mit
  `flutter_soloud` abgespielt (gleiches Prinzip wie das Metronom in Volti: dadurch genau im
  Takt). Gitarre zuerst mit der gezupften Saite aus Suona und Volti, die es schon gibt.
- **Zweite Stufe:** SoundFont-Klänge (SF2/SF3) für alle Instrumente. Welche Klangsammlung,
  entscheiden wir nach Lizenz und Grösse; grosse Sammlungen eventuell als Download nach der
  Installation.
- **Dritte Stufe:** Echtzeit-Klang für ein MIDI-Keyboard und beim Eingeben.

### Pakete (Vorschlag, alle GPL-tauglich)
`path_provider`, `archive`, `uuid`, `file_selector`, `share_plus`, `url_launcher`,
`window_manager` 0.5.x, `flutter_soloud`, `flutter_recorder`, `pdf`, `xml`, `desktop_drop`,
`flutter_localizations`. Wo möglich dieselben Versionen wie in Volti.

---

## 4. Das Notenmodell (Kurzfassung)

```
Stück (Titel, Untertitel, Komponist, Bearbeiter, Copyright, Tempo …)
 └─ Instrumente (Name, Kürzel, Klang, Transposition, Stimmung, Kapo)
     └─ Systeme pro Instrument (Noten, Tabulatur, Rhythmus, Schlagzeug)
 └─ Taktfolge (für alle Instrumente gleich: Taktart, Tonart, Wiederholungen, Häuser,
               Segno/Coda, Formteile, Tempo-Wechsel, Akkordsymbole)
     └─ pro Instrument und Takt: Stimmen (1–4)
         └─ Ereignisse: Akkord/Note oder Pause, Dauer, Punktierung, n-tolen, Vorschläge
             └─ Noten: Tonhöhe **mit Schreibweise** (Fis ≠ Ges), Saite und Bund,
                       Haltebogen, Techniken, Artikulation, Notenkopf
 └─ Spannen über mehrere Noten: Bögen, Crescendo, Oktavierung, Pedal, Triller, Let ring …
 └─ Liedtext (mehrere Strophen), Texte, Probenzeichen
 └─ Satz-Einstellungen (Seitenformat, Abstände, Schriftgrössen, Umbrüche von Hand)
```

- Jedes Element hat eine **ID** (UUID), damit Rückgängig, Abgleich und Verschieben sicher sind.
- Noten und Tabulatur sind **ein** Modell: Schreibt man in die Tabulatur, entsteht die Note,
  und umgekehrt. Scrivi wählt Saite und Bund selbst (bequemste Lage), man kann es ändern.
- **Klingende Tonhöhe** wird gespeichert, die Schreibweise für transponierende Instrumente
  und Gitarre (Violinschlüssel mit kleiner 8) wird beim Setzen berechnet, wie in Suona.

### Eigenes Dateiformat `.scrivi`
Eine ZIP-Datei mit `score.json` (Format `scrivi-score`, Version 1), Vorschaubild, optional
Bildern und Tonaufnahmen. Gut lesbar, gut zu sichern, versioniert.

---

## 5. Eingabe

- **Tastatur** (schnellste Art): Buchstaben für Tonnamen, Zahlen für Notenwerte, Pfeile
  für Oktave und Schritt, Kürzel für Pause, Punkt, Haltebogen, Vorzeichen. In der Tabulatur:
  Bundzahl tippen, Pfeil hoch/runter wechselt die Saite.
- **Stift/Maus:** Notenwert wählen, auf das Notensystem tippen (wie „Note setzen“ in Suona),
  Paletten mit Zeichen, Ziehen zum Verschieben.
- **Griffbrett** zum Antippen (aus Suona) und **Klaviatur** am unteren Rand.
- **Mikrofon:** Gitarre spielen, Scrivi erkennt den Ton (Tonerkennung aus Volti und Suona).
- **MIDI-Keyboard** ✅ (28. November 2026): Töne und Akkorde über die Tasten.
- **Handschrift** (ganz später, vielleicht).
- **Werkzeuge bei der Note** (Wunsch des Besitzers): Die Werkzeuge (Notenwerte, Pause, Punkt,
  Vorzeichen, Techniken …) schweben als kleine Leiste immer bei der Note, an der man gerade
  arbeitet, statt weit weg am Bildschirmrand. Mit dem Stift muss man so kaum hin und her.

---

## 6. Zusammenspiel mit der Familie

| App | Verbindung |
|---|---|
| **Volti** | „An Volti senden“: PDF (und später das Scrivi-Stück selbst) landet in Voltis Bibliothek, mit Tempo und Taktart in den Infos. Später zeigt Volti Scrivi-Stücke direkt an, mit Klang und mitlaufender Markierung. Gemeinsame Bausteine: Metronom, Stimmgerät, Tonerkennung, Dropbox-Abgleich. |
| **Suona** | ✅ (28. November 2026: „An Suona senden“, Lieder für die Akkord-Tour und Lehrpläne aus der Melodie) Scrivi als Werkzeug für Lehrpersonen: Lieder für die Akkord-Tour und Lehrpläne schreiben und an Suona geben. Gemeinsame Bausteine: Notensystem, Griffbrett, Notennamen (H/B), gezupfte Saite. |
| **Conti** | Keine inhaltliche Verbindung. Gemeinsam sind Gestaltung, Updater, Sicherungen und Dropbox-Abgleich. |

**Gemeinsamer Code:** Heute hat jede App ihre eigene Kopie von l10n, Theme, Updater,
Fensterknöpfen und Sync. Für Scrivi kopieren wir sie zuerst ebenfalls. Sobald es sich lohnt,
legen wir sie in ein gemeinsames Paket, das alle vier Apps benutzen.

---

## 7. Etappen

Grösse: S = eine bis zwei Sitzungen, M = einige Sitzungen, L = viele Sitzungen, XL = sehr viele.
Jede Etappe endet mit einem Release, das man ausprobieren kann.

| # | Etappe | Inhalt | Fertig, wenn … | Grösse |
|---|---|---|---|---|
| 0 | **Grundgerüst** ✅ | Flutter-Projekt, Theme, l10n, Fensterknöpfe, Updater, Fehlerprotokoll, Bau über GitHub Actions, README, CLAUDE.md, Lizenz | Scrivi startet auf Surface und Android und aktualisiert sich selbst | S |
| 1 | **Guitar-Pro-Dateien öffnen und zeigen** ✅ | Notenmodell; Einlesen von `.gp` (das Format der eigenen Dateien); Bibliothek mit Import und Vorschaubildern; Notensatz für ein Instrument: Schlüssel, Tonart, Taktart, Noten und Pausen, Punkte, Vorzeichen, Hälse, Balken, Haltebögen, Taktstriche, Wiederholungen, Häuser, Formteile, Akkordsymbole; Tabulatur darunter; Zeilen- und Seitenumbruch | die eigenen Stücke sehen in Scrivi sauber gesetzt aus | L |
| 2 | **Weitere Formate einlesen** ✅ | ältere Guitar-Pro-Dateien (`.gpx`, `.gp5/4/3`), MusicXML (für die Partitur-Dateien), MIDI | alle alten Dateien lassen sich öffnen | M–L |
| 3 | **Tabulatur vollständig** ✅ | alle Spieltechniken in Noten und Tab (Bending-Kurven, Vibrato, Flageolett, Tapping …), alle Stimmungen, Kapo, Rhythmus in der Tab, 7- und 8-saitige Gitarre, Bass | Gitarrenstücke mit allen Spieltechniken sehen vollständig aus | L |
| 4 | **Abspielen** ✅ | Abspiel-Liste, Gitarrenklang, Tempo, Schleife, Einzähler, Metronom, mitlaufende Markierung, Mischpult; danach SoundFont-Klänge | ein Stück klingt richtig, auch mit Wiederholungen, Bends und Slides | M–L |
| 5 | **Schreiben** ✅ | Cursor, Eingabe über Tastatur, Stift und Griffbrett, Auswahl, Kopieren, Rückgängig, Transponieren, Takte einfügen und löschen, Akkordsymbole, Liedtext, Titel | ein Leadsheet und eine Tab lassen sich vollständig in Scrivi schreiben | L |
| 6 | **Ausgeben** ✅ | PDF, PNG/SVG, MusicXML, MIDI, Tonspur (WAV), „An Volti senden“, Drucken | ein PDF ist bereit für Schüler und Band | M |
| 7 | **Partitur** (teilweise ✅: mehrere Stimmen schreiben, Schlagzeug schreiben) | Mehrere Instrumente, Klammern, Stimmen-Auszüge, Transposition, mehrere Stimmen pro System, Dynamik, Bögen, n-tolen, Vorschläge, Schlagzeug | ein Band-Arrangement mit Auszügen ist druckreif | XL |
| 8 | **Feinschliff Notensatz** | Kollisionen vermeiden, Abstände von Hand, Stilvorlagen, Schriften (Petaluma), Umbrüche, Kopf- und Fusszeilen | Ergebnis braucht kaum Handarbeit | L |
| 9 | **Extras** (Mikrofon, MIDI-Keyboard, Arbeitsblätter ✅) | Mikrofon-Eingabe, MIDI-Keyboard, Übungsblatt-Generator, Lieder an Suona, macOS, iPadOS | nach Wunsch | je M |

**Warum Einlesen so früh?** Die eigenen Guitar-Pro-Dateien sind das beste
Testmaterial. So sehen wir sofort an echten Stücken, wo der Notensatz noch hinkt, und Scrivi
ist schon zum Lesen und Abspielen nützlich, bevor man darin schreiben kann.

**Realistisch:** Nach den Etappen 0 bis 6 ersetzt Scrivi das Gitarren-Programm im Alltag
(Tabs, Leadsheets, Abspielen, PDF). Das Partitur-Programm ersetzt es nach Etappe 7 und 8
für Band und Ensemble. Für grosse Orchesterpartituren bleibt es lange schwächer.

---

## 8. Risiken und wie wir damit umgehen

| Risiko | Gegenmittel |
|---|---|
| Notensatz sieht „billig“ aus | Satzregeln aus der Fachliteratur (Elaine Gould, *Behind Bars*), Bild-Vergleichstests für jede Regel, eigene Stücke als Prüfstein |
| Langsam bei grossen Stücken | nur geänderte Systeme neu setzen, Systeme als Bild zwischenspeichern, früh auf dem Surface messen |
| Guitar-Pro-Dateien mit Eigenheiten | viele echte Dateien als Testsammlung, unbekannte Teile überspringen statt abbrechen, Hinweis was fehlte |
| Klang klingt künstlich | gute, lizenzfreie Klangsammlung wählen, Gitarre mit eigenen Effekten (Bend, Slide, Palm Mute) |
| PDF und Bildschirm unterschiedlich | beide zeichnen aus derselben Zeichenliste mit denselben Vektor-Umrissen |
| Projekt wird zu gross | jede Etappe ist einzeln nützlich; klare Reihenfolge, Wünsche kommen in eine Liste |

---

### Stand nach Etappe 1 (26. November 2026)

Fertig: Notenmodell und Notensatz als eigenes Paket (`packages/scrivi_core`), Einlesen von
`.gp`, Bibliothek mit Import (Dateien, Ordner, Ziehen), Vorschaubildern, Suche und Papierkorb,
Notenansicht mit Seiten, Zoom und Blättern, Spurwahl. Geprüft mit den vier Beispieldateien.

Bewusst noch offen (kommt später):
- Vorschlagsnoten (werden übersprungen, verschieben aber nichts) → Etappe 3
- Griffbilder über den Noten → Etappe 3
- Mehrere Stimmen pro System sind angelegt, aber noch kaum geprüft → Etappe 7
- Ausgabe als PDF/SVG: Die Zeichenliste kann schon SVG, in der App kommt es mit Etappe 6

### Stand nach Etappe 2 (26. November 2026)

Fertig: Guitar Pro 3, 4, 5 (Binärformat), Guitar Pro 6 (`.gpx`), MusicXML (`.musicxml`, `.xml`,
`.mxl`, auch die seltene „timewise“-Form) und MIDI. Geprüft mit 90 GP3/4/5-, 36 GPX- und 67
MusicXML-Testdateien aus dem offenen Notenprojekt alphaTab (nur lokal, nicht im Projekt) und
eigenen Tests für jedes Format. Die Bibliothek nimmt alle Formate an und behält die Endung.

Bewusst offen:
- **Sibelius-Dateien (`.sib`)** bleiben geschlossen: Weg über MusicXML (siehe oben).
- MIDI: Achteltriolen werden erkannt ✅ (28. November 2026), Schlagzeug ohne Schlagzeug-Notation.
- MusicXML: Klavier mit zwei Systemen erscheint als zwei Spuren; die gemeinsame Darstellung kommt
  mit der Partitur (Etappe 7).
- Bei Dateien ohne gespeicherte Tonhöhe (ältere Guitar-Pro-Formate) zählen Bundzahlen ab dem
  Kapodaster ✅ (geprüft, Test mit Kapo).

### Stand nach Etappe 3 (26. November 2026)

Fertig: Vorschlagsnoten (klein, mit Querstrich und Bogen, auch in der Tab), Vibrato,
Flageolett, Tapping, Anschlag auf/ab, Tremolo-Picking, Fermaten. Griffbilder aller Akkorde oben auf
der ersten Seite: aus der Datei (`.gp`, `.gpx`, `.gp3/4/5`, mit Barré), sonst aus einer eingebauten
Sammlung für Normalstimmung (offene Griffe, Schrägstrich-Akkorde wie D/F♯, sonst Barré auf der
E- oder A-Saite). Saitennamen vor der Tab bei besonderen Stimmungen (deutsch mit H), „Capo n“.
Drei Ansichten: Noten + Tab, nur Noten, nur Tab mit Rhythmus darunter (Wahl wird gemerkt).
Geprüft mit allen Spuren aller 198 Testdateien in allen drei Ansichten und den vier eigenen Liedern.

Bewusst offen:
- Bending-Kurven mit mehreren Punkten (z. B. Bend–Release–Bend) ✅ (29. November 2026): ein Pfeil pro
  Bewegung, jeder mit seiner Stufe.
- Tremolo-Picking ist nur mit selbst gebauten Beispielen geprüft.
- Mit Kapo zeigt Scrivi nur Griffbilder aus der Datei (ob die Akkordnamen dann klingend oder als
  Griff gemeint sind, ist von Datei zu Datei verschieden).
- Ganze Noten in der reinen Tab-Ansicht ✅ (29. November 2026): kleiner offener Notenkopf darunter.

### Stand nach Etappe 4 (26. November 2026)

Fertig: Abspiel-Liste im Kern (`packages/scrivi_core/lib/src/playback`): Wiederholungen, Häuser,
D.C./D.S. (al Fine, al Coda), Tempowechsel, Haltebögen, Vorschläge, Anschlag, Tremolo, Fermaten.
Klangerzeugung ohne Klangdateien: schwingende Saite mit veränderlicher Tonhöhe (Bendings, Slides,
Vibrato), Palm Mute, gedämpfte Noten, Flageolett, Verzerrung; Bass, Klavier, Orgel, Streicher,
Bläser, Flöte, Flächen, Schlagzeug. Jede Spur wird im Hintergrund als Tonspur gerechnet (ein Lied:
etwa 2 Sekunden) und mit `flutter_soloud` als eigene Stimme gespielt, das Metronom ebenso.
In der App: Leiste unten (Abspielen, Anfang, Stelle, Tempo, Einzähler, Metronom, Schleife,
Mischpult), mitlaufende Markierung mit Mitblättern, Takt antippen zum Springen, Leertaste,
Bildschirm bleibt beim Abspielen wach (Windows). Dazu: Hochscrollen zoomt nicht mehr (eigene
Steuerung für Scrollen und Zoomen). Geprüft mit Tests (Reihenfolge, Zeiten, Tonhöhe auf wenige
Cent genau) und in der Linux-App mit einer virtuellen Soundkarte.

Bewusst offen:
- Klang ist gerechnet, nicht aufgenommen: gut zum Üben, aber kein Studio-Klang. SoundFont-Klänge
  als nächste Stufe (Lizenz und Grösse der Sammlung klären).
- Ein anderes Tempo rechnet die Tonspuren neu (ein paar Sekunden Warten).
- Gehört habe ich (Claude) den Klang nicht selbst, nur gemessen: Rückmeldung zum Klang erwünscht.
- Mehrere Spuren mit Wiederholungen nur mit Testdaten geprüft.

### Stand nach Etappe 5 (26. November 2026)

Fertig: eigenes Format `.scrivi` (lesbarer Text, Lesen und Schreiben, Rundlauf-Tests). Bearbeiten im
Kern (`ScoreEditor`): Überschreib-Eingabe, bei der jeder Takt voll bleibt (Pausen füllen zuerst bis
zum nächsten Schlag auf), Bundzahl oder Notenname, Stift ins Notensystem, Akkorde aus mehreren
Saiten, Notenwerte, Punkt, Triole, Pause, Haltebogen, Halbton, Spieltechniken, Fermate,
Akkordsymbol, Text, Liedtext, Takte einfügen/löschen, Taktart, Tonart, Tempo, Wiederholungen,
Formteil, Doppelstrich, Titel, Transponieren (mit Bünden, Tonart und Akkordsymbolen), Kopieren,
Ausschneiden, Einfügen, Rückgängig/Wiederholen. Gitarre: Saite und Bund werden bequem gewählt
(nahe beim vorigen Ton bzw. bis Bund 12). In der App: Bearbeiten-Knopf, **Werkzeugleiste, die beim
Cursor schwebt** (Wunsch des Besitzers), Tastatur, Antippen setzt Cursor (Takt, Schlag, Saite),
„Neues Stück“, automatisches Speichern (Original importierter Dateien bleibt in „Originale“),
Wiedergabe folgt den Änderungen.

Bewusst offen:
- Geschrieben wird nur in Stimme 1 einer Spur; zweite Stimmen und Schlagzeug-Eingabe → Etappe 7.
- Nach jeder Änderung wird das ganze Stück neu gesetzt. Bei langen Stücken auf dem Surface messen;
  falls zu langsam: nur die betroffenen Zeilen neu setzen.
- Vorschlagsnoten, Dynamik, Gabeln, Häuser und D.C./D.S. lassen sich noch nicht schreiben (nur lesen).
- Griffbrett zum Antippen (aus Suona) fehlt noch; die Bundzahlen-Tasten in der Werkzeugleiste
  ersetzen es vorerst.

### Schreiben neu gedacht (27. November 2026)

Rückmeldung des Besitzers: Scrivi ist zum Schreiben da, ein Bearbeiten-Modus ist falsch; die
Aufteilung des bisherigen Gitarren-Programms gefällt (Werkzeuge links, Noten Mitte, Eigenschaften
rechts, Spuren unten), nicht aber die Anordnung der Werkzeuge und das Aussehen. Kein Ring-Menü
(verdeckt die Noten), kein automatisches Weiterspringen (Akkorde!), Notenzeichen statt Wörter mit
schnell erscheinendem Hinweis. Vorschlag mit Skizze:
https://claude.ai/artifact/GpYAHjvszpKnWipUK5Lvgt

Plan in fünf Schritten:
1. **Neuer Bildschirm, immer schreiben** ✅ – obere Leiste (Bereiche ein/aus, Rückgängig, Zoom,
   Abspielen ab Cursor, Anzeige Spur/Takt/Zeit/Tempo/Taktart/Tonart, Tempo %, Schleife, Metronom,
   Einzähler, Mischpult, Ansicht, Suche), Werkzeugspalte links (Gruppen, Notenzeichen, Hinweis nach
   0,15 s, aktiv/blass, nur passende Werkzeuge, Suchfeld), Griffbrett unten (Akkorde durch weitere
   Saiten, Töne des Takts blass), Ton beim Eingeben, Befehlssuche (Strg+K).
2. **Aussehen wie ein Tonstudio-Programm** ✅ (Wunsch des Besitzers) – Spur-Bahnen unten (Lineal
   mit Taktnummern, Formteile als Farbbänder, Schleife durch Ziehen, pro Spur Name, Stumm, Solo,
   Lautstärke und die Takte als Kästchen mit kleinen Notenstrichen, Abspiel-Linie, Strg + Mausrad
   zoomt), Eigenschaften rechts (am Cursor, Takt, Spur mit Klang/Stimmung/Kapo/Lautstärke/
   Links-Rechts, Stück), Endlos-Ansicht (alle Takte in einer langen Zeile, waagrecht), Spuren
   hinzufügen, umbenennen, löschen, Klang wählen, Stimmung und Kapo ändern (Töne oder Griffe
   bleiben). Noch offen: Reiter für mehrere Stücke.
3. **Schnell-Eingaben** ✅ – Akkordzeile tippen („G | Em | C D | Am7“, % wiederholt, - hält), dazu
   gleich ein Begleitmuster; Begleitmuster für einen Bereich (Anschlag: Ganze, Viertel, Achtel,
   Pop/Folk, Rock, Bass und Schlag, Offbeat; Zupfen: auf und ab, Wechselbass, Arpeggio; 3/4 und
   6/8) mit Griffen aus der Griffbibliothek oder selbst gesucht (andere Stimmungen, Kapo);
   Liedtext als ganzen Text einfügen (Silben mit -, _ hält); Formteil wiederholen (alle Spuren,
   nach dem Cursor oder am Ende).
   Dazu (27. November 2026): transponierende Instrumente (Spur „Notiert in“, Ansicht
   „transponiert“), Swing ab einem Takt, drei Beispielstücke auf der Startseite.
4. Stift-Gesten, waagrechte Band-Ansicht.
5. Mikrofon-Eingabe (einstimmig).

Weitere Reihenfolge (vom Besitzer am 27. November 2026 bestätigt): 1. Drucken, PDF, MusicXML und
MIDI ausgeben ✅; 2. Stift-Gesten ✅; 3. Band-Ansicht (alle Spuren als Partitur) ✅; 4. Klang verfeinern ✅
(Mischpult in der Datei, Hall, Stereo, gedämpfte Noten und Flageoletts als Aufnahmen);
5. Mikrofon-Eingabe ✅; 6. Reiter für mehrere Stücke, schnellere Vorbereitung beim Abspielen ✅.

### Ausgeben (27. November 2026)

*Exportieren …* (Strg+E, Gruppe „Stück“): **PDF** der gewählten Spur oder aller Spuren, in der
Ansicht vom Bildschirm (Noten/Tab, transponiert), immer als A4-Seiten; Notenzeichen als Umrisse,
Texte mit eingebetteten Schriften. **MusicXML** mit allen Spuren (Saite/Bund, Stimmung, Kapo,
Akkorde, Liedtext, Tempo, Formteile, Wiederholungen, Häuser, Schlagzeug), klingend geschrieben;
Scrivi liest die eigene Ausgabe verlustfrei wieder ein (Tests mit den Beispielstücken). **MIDI**
(Typ 1) so, wie es klingt: Wiederholungen ausgeschrieben, Tempo, Taktart, Tonart, Klang pro Spur,
Bendings. *Drucken …* (Strg+P) öffnet das PDF im PDF-Programm des Systems; auf Android landet es
in `Dokumente/Scrivi`. Noch offen: PNG/SVG, Tonspur (WAV), „An Volti senden“.

### Stift-Gesten (27. November 2026)

Der Stift schreibt, der Finger blättert und zoomt. Antippen setzt eine Note (auf einer Note:
Akkordton dazu; an derselben Stelle ändert sich nichts), waagrechter Strich wählt aus,
Durchkritzeln löscht die Noten darunter, kurzer Strich nach oben/unten = Halbton höher/tiefer,
Radierer-Ende oder Stift-Taste löscht. Die Spur des Stifts erscheint beim Zeichnen (Radierer rot).
Das Werkzeug „Maus und Finger schreiben wie der Stift“ gibt der Maus dieselben Gesten.

### Partitur (27. November 2026)

*Ansicht → Partitur (alle Spuren)*: alle Spuren einer Zeile untereinander, Namen links (ab der
zweiten Zeile gekürzt), Klammer und Linie über alle Spuren. Gleiche Zeitpunkte stehen in allen
Spuren genau übereinander. Formteile, Tempo, Häuser, Sprünge und Taktnummern nur über der obersten
Spur; Akkorde, Text und Dynamik bei jeder Spur. Antippen wählt die Spur. Im PDF: diese Spur, alle
Stimmen einzeln oder die Partitur. Noch offen: leere Spuren ausblenden, Gruppen (Klammern für
Bläser/Streicher), Takte über mehrere Systeme durchziehen, Endlos-Ansicht als Partitur.

### Klang verfeinert (27. November 2026)

Mischpult (Lautstärke, links/rechts, stumm, solo) wird mit dem Stück gespeichert; Hall für das
ganze Stück (Mischpult und Eigenschaften, gespeichert); „Im Raum verteilen“ stellt die Spuren wie
eine Band links und rechts auf. Gedämpfte Noten und Flageoletts klingen aus den aufgenommenen
Gitarren statt gerechnet. Offen: echte Stereo-Aufnahmen (würden die Klangsammlung verdoppeln).

### Vorspielen über das Mikrofon (27. November 2026)

Werkzeug „Vorspielen“ (Taste M): Scrivi hört zu (einstimmig) und schreibt jeden erkannten Ton
mit dem gewählten Notenwert an den Cursor, Saite und Bund nahe beim vorigen Ton, dann weiter.
Tonerkennung wie in Suona (YIN); ein Ton zählt nach etwa 0,15 s klarem Klingen, derselbe Ton
nochmals nach einer Pause oder einem neuen Anschlag. Beim Abspielen schreibt das Mikrofon nicht
mit. Bass bis E1. Getestet mit den aufgenommenen Gitarren und Bässen der Klangsammlung.
Offen: Rhythmus aus dem Spiel ableiten (heute bestimmt der gewählte Notenwert die Länge),
Akkorde.

### Fehlende Zeichen, Paket 1 (27. November 2026)

Vorzeichen ♯ ♭ ♮ 𝄪 𝄫 und zur Erinnerung in Klammern, Doppelpunkt, Quintolen/Sextolen/Septolen
(Eingabe in die freien Plätze behält die Gruppe), Vorschlagsnoten schreiben, ppp und fff, 8va/8vb/
15ma/15mb, Häuser, Segno/Coda/D.C./D.S./Fine/To Coda als Werkzeuge, Wiederholungszeichen für einen
oder zwei Takte. Neue Werkzeuggruppe „Vorzeichen“. Paket 2 (Gitarre) ✅: Slides hinein/hinaus,
künstliche und Pinch-Flageoletts, weites Vibrato, Tremolo-Picking, Whammy-Dip, Ein-/Ausblenden,
Anschwellen, Slap/Pop, Triller, Arpeggio, Rasgueado (mit Klang; noch nicht aus Guitar-Pro-Dateien
gelesen). Paket 3 ✅: Fingersätze beider Hände, Saitennummern im Kreis, Pedal (klingt mit). Offen:
Wiederholungszeichen (%) noch nicht in MusicXML; Pinch-Flageolett, Slides hinein/hinaus und Ein-/
Ausblenden gibt es in MusicXML nicht (bleiben nur in .scrivi). Gelesen aus Guitar-Pro-Dateien und
MusicXML (28. November 2026): Fingersätze, Flageolett-Arten, weites Vibrato, Triller, Slap/Pop,
Arpeggio, Rasgueado, Ein-/Ausblenden, Tremolo-Hebel, 8va/15ma, Pedal, Erinnerungs-Vorzeichen.

### Akkordsymbole einstellen (27. November 2026)

Wunsch des Besitzers: die Schreibweise der Akkordsymbole selbst wählen. Pro Stück: Moll, grosse
Septime, Wörter oder Zeichen für vermindert/übermässig/halbvermindert, ♯/♭ oder +/−, Klammern,
Zusätze hochgestellt, SUS/ADD gross, „sus4“ oder „sus“, Grundtöne B oder H, Griffbilder ein/aus.
Scrivi zerlegt die getippten Namen und schreibt sie einheitlich; unbekannte bleiben, wie sie sind.
Zweite Runde (28. November 2026): alle Einstellungen wie auf dem Bild des Besitzers (Darstellung mit
Griffbildern über den Noten, Dreiklänge, grosse Septime, veränderte Töne gestapelt oder linear, Wörter,
+ ° ø, Grundton, Klammern, Sprache), Zeichen aus Bravura, hochgestellte Spannungstöne.

### Seitenlayout (Wunsch vom 27. November 2026, geplant)

Der Besitzer will die ganze Seite selbst gestalten können. Entwurf:
https://claude.ai/artifact/XThBrPiw5wKSbRibbnX1Vr. Entscheid: eigener Knopf „Layout“ (Modus), mit
Anfassern; jedes Element hängt an einem Anker, angezeigt werden die Abstände waagrecht und senkrecht.
- Schritt 1 ✅: Elemente ausserhalb der Notenlinien verschieben (Kopf, Fuss, Akkorde, Text, Dynamik,
  Formteile, Tempo), Pfeiltasten, zurücksetzen.
- Schritt 2 ✅: Seite einrichten (Papier, quer, Ränder, Notengrösse, Zeilenabstand, Noten-Dichte, Takte
  pro Zeile, Taktnummern, Seitenzahlen), sofort sichtbar, auch im PDF.
- Schritt 3 ✅: Zeilen- und Seitenumbrüche (auch „nie hier“ und Zeile zusammenhalten), Zeilen einzeln
  hoch und runter ziehen.
- Schritt 4 ✅ (28. November 2026): Schriften und Grössen für Titel, Akkorde, Liedtext und übrige
  Texte (Modern = Sora, Schlicht = IBM Plex Sans, Klassisch = EB Garamond, Handschrift = Kalam; alle
  OFL, auf Latein gekürzt); Vorlage für neue Stücke (Seite, Schriften, Akkordsymbole); Liedtext,
  Fingersätze und das Feld der Griffbilder lassen sich verschieben.
- Hinweise (P.M., let ring, A.H. …), Bindebögen, Bendings und Gabeln verschieben ✅ (28. November 2026).
- Takte pro Zeile mit + / − am Zeilenende ✅ (28. November 2026, Wunsch des Besitzers; ersetzt das
  Umbruch-Menü per Rechtsklick), dazu „neue Seite danach“. Alles abwählen durch Tippen ins Leere.
- Arbeitsblätter ✅ (28. November 2026): Tonleitern, Akkordblätter, leere Blätter.
- Verbindung zu Volti ✅ (28. November 2026): An Volti senden (PDF mit Angaben, Änderungen gehen von
  selbst mit), in Volti „In Scrivi bearbeiten“; nur am Computer.
- Partitur für die Band ✅ (28. November 2026): Klammern um Instrumentgruppen, geschweifte Klammer
  um Instrumente mit zwei Notenzeilen, leere Spuren pro Zeile ausblenden. Einzelstimmen mit eigenem
  Layout ✅ (Umbrüche und Verschiebungen pro Ansicht).
- Bindebögen ✅ und Klaviatur zum Antippen ✅ (28. November 2026).
- MIDI-Keyboard ✅ (28. November 2026): ein Keyboard am USB-Anschluss schreibt Töne an den Cursor;
  Tasten, die zusammen angeschlagen werden, werden ein Akkord (je Ton eine eigene Saite).

### Mischpult in den Spuren, Menü „Ansicht“ (27. November 2026)

Rückmeldung des Besitzers: Die Ein/Aus-Knöpfe oben waren unverständlich (und taten nichts mehr);
ein eigenes Mischpult-Fenster braucht es nicht. Jetzt: Menü „Ansicht“ neben „Datei“ mit Häkchen
für Werkzeugspalte, Leiste am Cursor, Griffbrett, Spuren und Eigenschaften (dazu Seiten/Partitur/
Endlos, transponiert, Noten/Tab); „Speichern“ oben nur bei ungesicherten Änderungen; Einstellungen
im Menü „Datei“. Die Spuren unten sind das Mischpult: Drehknopf links/rechts pro Spur, Master-Spur
mit Gesamtlautstärke (im Stück gespeichert), Hall und „Im Raum verteilen“; der Bereich lässt sich
am oberen Rand höher und niedriger ziehen und scrollt bei vielen Spuren. Copyright bekommt das
©-Zeichen von selbst.

### Reiter und schneller Start (27. November 2026)

Mehrere Stücke gleichzeitig offen: Reiterleiste unter der oberen Leiste (ab zwei Stücken),
„Weiteres Stück öffnen“ (Strg+O) zeigt die Startseite zur Auswahl, Strg+Tab wechselt, Strg+W bzw.
das Kreuz schliesst (bei Entwürfen mit Rückfrage). Ein verborgenes Stück spielt nicht und hört
nicht zu. Abspielen: Der Klang wird nach dem Öffnen und nach Änderungen still im Hintergrund
gerechnet, und nur geänderte Spuren werden neu gerechnet (gemessen bei elf Spuren: nach einer
Änderung 1 von 11, Start in 3 ms statt mehrerer Sekunden).

### Dateien statt Bibliothek (27. November 2026)

Entscheid des Besitzers: keine Bibliothek. Stücke sind `.scrivi`-Dateien, gespeichert, wo man
will. Startseite mit *Neues Stück* (Vorlagen: Gitarre mit Tab, Gitarre nur Noten, Bass,
Leadsheet, Eigene), *Öffnen …* und *Zuletzt geöffnet*; keine Seitenleiste mehr (Einstellungen über
das Zahnrad), ein Stück füllt den ganzen Bildschirm. Neue Stücke sind bis zum ersten Speichern
Entwürfe (laufend gesichert). Andere Formate werden nie überschrieben. Die Stücke der früheren
Bibliothek erscheinen beim ersten Start unter *Zuletzt geöffnet*. Windows: `.scrivi` per
Doppelklick.

## 9. Entscheidungen (26. November 2026)

1. **Umfang:** alles, was unter Punkt 1 steht.
2. **Alte Dateien:** sehr viele Guitar-Pro-Dateien. Vier Beispiele liegen vor (siehe unten).
3. **Bibliothek:** ~~Scrivi verwaltet seine Stücke selbst wie Volti~~ – am 27. November 2026 geändert: Stücke sind Dateien, siehe „Dateien statt Bibliothek“. Ursprünglich: Import und Export
   einzelner Dateien.
4. **Name:** Scrivi.

## 10. Was die eigenen Dateien brauchen

Ausgewertet wurden vier Beispiele (Worship-Lieder, je eine Gitarrenstimme). Sie sind
urheberrechtlich geschützt und kommen deshalb **nicht** ins öffentliche Projekt; sie dienen nur
lokal zum Prüfen.

- **Format:** `.gp` (neueres Format: eine ZIP-Datei mit `Content/score.gpif`, einer XML-Datei).
  Das ist das am besten lesbare der Guitar-Pro-Formate, ein guter Start.
- **Aufbau:** eine Spur „Overdriven Guitar“, Standardstimmung E A D G H E, 24 Bünde, ohne Kapo,
  53 bis 81 Takte, 4/4, Tempo um 78.
- **Was darin vorkommt** (danach richtet sich die Reihenfolge in Etappe 1):
  - **Formteile** (INTRO, VERSE 1, CHORUS, BRIDGE …) in jedem Stück
  - **Akkordsymbole** sehr häufig, dazu **Griffbilder**
  - **Wiederholungen** und **Häuser** (1., 2. …) sehr häufig, Doppelstriche
  - **Haltebögen**, **Slash-Rhythmus** (Schrägstriche statt Noten)
  - **Palm Mute**, **Slide**, **Hammer-on/Pull-off**, gedämpfte Noten (x), ein **Bending**
  - **Crescendo/Decrescendo-Gabeln**, freier Text, einmal Liedtext
  - Klangeinstellungen (Verzerrer usw.): werden beim Einlesen übergangen
- **Folgerung:** Die Stücke sind eher Bandcharts als dichte Notensätze. Formteile,
  Akkordsymbole, Wiederholungen und Slash-Rhythmus gehören deshalb schon in Etappe 1, nicht erst
  später.

### Nachtrag 29.11.2026: Jazz-Klassiker
- ✅ Zehn gemeinfreie Stücke als Beispiele (Karte „Jazz-Klassiker“ auf der Startseite), nach den Original-Notenblättern geschrieben.
- Offen, weil keine freie Vorlage mit Gesangsstimme gefunden wurde (nicht aus dem Gedächtnis schreiben): Indiana, Yes Sir That's My Baby, King Porter Stomp, In a Mist, The Man I Love, Someone to Watch Over Me, 'S Wonderful (nur Tanzorchester-Stimmen), Oh Lady Be Good, Tea for Two, Just a Closer Walk with Thee, Down by the Riverside, Careless Love. Bringt der Besitzer ein Notenblatt, werden sie nachgetragen.

### Nachtrag 14.12.2026: Ausblenden
- ✅ Elemente ausblenden (Pausen, Tempo, Akkorde, Texte, Kopf, Griffbilder …): am Bildschirm grau, beim Drucken und Exportieren weg.
- ✅ Tastenkürzel: Belegungen Scrivi, Sibelius, Guitar Pro 7; eigene Tasten; Export und Import.
- ✅ Griffbilder von Hand ändern: Doppelklick auf ein Griffbild (oben oder über den Noten), Punkte, ○ und × antippen, oberster Bund, Barré; gilt für alle gleichnamigen Akkorde der Spur.
- ✅ Texte: jede Textart einzeln in Punkt, fett, kursiv, unterstrichen (Menü Datei → Texte …); Doppelklick auf einen Text ändert Inhalt und Aussehen direkt am Blatt, bei Akkorden, Liedtext, Text, Formteil und Tempo auch nur für dieses Element.
- ✅ Eigene Grössen für Untertitel, Interpret, Griffbilder oben und Griffbilder über den Noten; Ziehen im Layout mit Vorschau (Zeilen und Elemente gehen gleich mit, ein Rückgängig-Schritt); Rückgängig auch im Layout-Modus.

### Nachtrag 16.12.2026: Auftakt, Schlüsselwechsel, rit./accel., Mehrtaktpausen
- ✅ Auftakt: der erste Takt kürzer (Werkzeug „Auftakt“ in der Gruppe Takt); er zählt als Takt 0, das Metronom zählt trotzdem einen ganzen Takt ein; MusicXML hin und zurück.
- ✅ Schlüsselwechsel mitten im Stück (Werkzeug „Schlüssel“): Violin-, Gitarren-, Bass-, Alt- und Tenorschlüssel ab dem Cursor bzw. für die Auswahl, klein nach dem Taktstrich gezeichnet.
- ✅ rit., accel. und a tempo: über die Auswahl oder ab dem Cursor bis zum Ende des nächsten Takts, mit Strichlinie; beim Abspielen und im MIDI wird es langsamer bzw. schneller (Stärke unter Eigenschaften → Takt).
- ✅ Mehrtaktpausen in Einzelstimmen: leere Takte hintereinander als ein Balken mit Zahl (abschaltbar unter Seite einrichten); der Takt mit dem Cursor erscheint beim Schreiben einzeln.

### Nachtrag 23.12.2026: Neues Aussehen, Version 0.2
- ✅ Neue Anordnung nach dem Entwurf, mit den bisherigen Farben, Verläufen und dem Logo: Werkzeugspalte mit fünf Knöpfen pro Reihe und den Stimmen in der Kopfzeile „Noten“, ruhigere Überschriften, Anzeige oben mit grossem Takt, Abspielknopf im Verlauf, Griffbrett mit 15 Bünden.
- ✅ Startseite: Vorlagen als eine Leiste, Beispiele mit ihrer ersten Notenzeile, grössere Vorschaubilder unter *Zuletzt geöffnet*.
- ✅ Kein Aufblühen beim Antippen von Knöpfen.
- ✅ Versionsnummer 0.2 (ab Build 71).

