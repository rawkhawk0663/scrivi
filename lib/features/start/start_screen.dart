import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:scrivi_core/scrivi_core.dart' as core;

import '../../app/device_settings.dart';
import '../../app/error_log.dart';
import '../../app/single_instance.dart';
import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/window_buttons.dart';
import '../../core/files/recent_files.dart';
import '../../core/files/score_files.dart';
import '../../core/files/thumbnails.dart';
import '../../widgets/glyph_tile.dart';
import '../../widgets/visuals.dart';
import '../score/edit_tools.dart';
import '../score/score_tabs.dart';
import '../settings/help_dialog.dart';
import '../settings/settings_screen.dart';
import 'worksheet_dialog.dart';

/// Startseite: neues Stück (Vorlagen), Datei öffnen, zuletzt geöffnete Stücke.
class StartScreen extends StatefulWidget {
  const StartScreen({super.key, this.initialFile, this.pick = false});

  /// Beim Start mitgegebene Datei (Doppelklick auf eine .scrivi-Datei).
  final String? initialFile;

  /// Nur auswählen (für einen neuen Reiter): gibt den Pfad zurück, statt das Stück zu öffnen.
  final bool pick;

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> {
  final _search = TextEditingController();
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    final f = widget.initialFile;
    if (f != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(f));
    // Beim allerersten Start die Kurzanleitung (nicht, wenn gleich ein Stück aufgeht)
    if (f == null && !widget.pick) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final s = context.getInheritedWidgetOfExactType<SettingsScope>()?.settings;
        if (mounted && s != null) showHelpOnFirstStart(context, s);
      });
    }
    // Datei von einem weiteren Start (z. B. „In Scrivi bearbeiten“ aus Volti): in die offenen
    // Reiter, sonst hier öffnen
    if (!widget.pick) {
      _requests = SingleInstance.requests.stream.listen((path) {
        if (!mounted || !File(path).existsSync()) return;
        final here = ScoreTabs.openHere;
        if (here != null) {
          here(path);
        } else {
          _open(path);
        }
      });
    }
  }

  StreamSubscription<String>? _requests;

  @override
  void dispose() {
    _requests?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _open(String path) {
    if (!File(path).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Die Datei gibt es nicht mehr: $path', 'The file no longer exists: $path'))),
      );
      return;
    }
    if (widget.pick) {
      Navigator.of(context).pop(path);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ScoreTabs(path: path)));
  }

  Future<void> _openDialog() async {
    final file = await openFile(
      acceptedTypeGroups: [XTypeGroup(label: tr('Notendateien', 'Music files'), extensions: ScoreFiles.readable)],
      confirmButtonText: tr('Öffnen', 'Open'),
    );
    if (file != null && mounted) _open(file.path);
  }

  Future<void> _new(core.Score score) async {
    final recent = RecentScope.of(context);
    try {
      final path = await recent.newDraft(score);
      if (mounted) _open(path);
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Neues Stück');
    }
  }

  void _preset(core.NewPieceKind kind) => _new(_template(core.ScoreEditor.newScore(kind: kind)));

  /// Vorlage für neue Stücke (Seite einrichten, Schriften, Akkordsymbole), falls gespeichert.
  core.Score _template(core.Score score) =>
      context.getInheritedWidgetOfExactType<SettingsScope>()?.settings.applyTemplate(score) ?? score;

  /// Beispielstück öffnen: als neuer Entwurf, damit das Beispiel selbst unverändert bleibt.
  Future<void> _example(String asset) async {
    try {
      final data = await rootBundle.load('assets/examples/$asset');
      final score = core.GpReader.read(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      await _new(score);
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Beispiel öffnen: $asset');
    }
  }

  /// Gemeinfreie Jazz-Klassiker zur Auswahl; das gewählte Stück öffnet sich wie ein Beispiel.
  Future<void> _classics() async {
    final asset = await showDialog<String>(
      context: context,
      builder: (context) {
        final c = context.scrivi;
        return Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 24, 4),
                  child: Text(tr('Jazz-Klassiker', 'Jazz classics'), style: Theme.of(context).textTheme.titleLarge),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(
                    tr(
                      'Gemeinfreie Stücke, geschrieben nach den Original-Notenblättern: Melodie, Akkorde und Bass. '
                          'Das Stück öffnet sich als Entwurf.',
                      'Public-domain pieces, written from the original sheet music: melody, chords and bass. '
                          'The piece opens as a draft.',
                    ),
                    style: TextStyle(color: c.muted, fontSize: 13),
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final p in _classicPieces)
                        ListTile(
                          leading: Icon(p.piano ? Icons.piano_outlined : Icons.queue_music_rounded),
                          title: Text(p.title),
                          subtitle: Text('${p.composer} · ${p.year} · ${p.style()}'),
                          onTap: () => Navigator.of(context).pop(p.asset),
                        ),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(tr('Abbrechen', 'Cancel')),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (asset != null && mounted) await _example(asset);
  }

  /// Arbeitsblatt für den Unterricht (Tonleiter, Akkorde) als neuer Entwurf; ein leeres Blatt
  /// druckt der Dialog selbst.
  Future<void> _worksheet() async {
    final s = await askWorksheet(context);
    if (s == null || !mounted) return;
    await _new(_template(s));
  }

  Future<void> _custom() async {
    final s = await askNewPiece(context);
    if (s == null || !mounted) return;
    await _new(
      _template(
        core.ScoreEditor.newScore(
          title: s.title,
          artist: s.artist,
          kind: s.kind,
          time: s.time,
          key: s.key,
          tempo: s.tempo,
          bars: s.bars,
        ),
      ),
    );
  }

  Future<void> _menu(RecentEntry e, Offset at) async {
    final recent = RecentScope.of(context);
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx + 1, at.dy + 1),
      items: [
        PopupMenuItem(value: 'open', child: Text(tr('Öffnen', 'Open'))),
        PopupMenuItem(
          value: 'remove',
          child: Text(
            e.draft ? tr('Entwurf löschen …', 'Delete draft …') : tr('Aus der Liste entfernen', 'Remove from the list'),
          ),
        ),
      ],
    );
    if (!mounted || choice == null) return;
    if (choice == 'open') {
      _open(e.path);
    } else if (choice == 'remove') {
      if (e.draft) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(tr('Entwurf löschen?', 'Delete draft?')),
            content: Text(
              tr(
                '„${e.displayTitle}“ wurde nie gespeichert und ist danach weg.',
                '“${e.displayTitle}” was never saved and will be gone.',
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Abbrechen', 'Cancel'))),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Löschen', 'Delete'))),
            ],
          ),
        );
        if (ok != true) return;
      }
      await recent.remove(e.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recent = RecentScope.of(context);
    final q = _search.text.trim().toLowerCase();
    final entries = recent.entries
        .where(
          (e) =>
              q.isEmpty ||
              e.displayTitle.toLowerCase().contains(q) ||
              e.artist.toLowerCase().contains(q) ||
              e.path.toLowerCase().contains(q),
        )
        .toList();

    // Fenster ziehen am Kopf; kein Doppelklick, sonst reagieren die Knöpfe verzögert.
    final header = WindowDragArea(
      doubleTapMaximizes: false,
      child: Container(
        height: 64,
        padding: EdgeInsets.only(left: 20, right: hasWindowButtons ? windowButtonsWidth : 12),
        child: Row(
          children: [
            if (widget.pick) ...[
              IconButton(
                tooltip: tr('Zurück zum Stück', 'Back to the piece'),
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 4),
            ],
            const ScriviMark(size: 34),
            const SizedBox(width: 12),
            Text('Scrivi', style: theme.textTheme.titleLarge),
            const Spacer(),
            Tooltip(
              message: tr('Datei öffnen  (Strg+O)', 'Open a file  (Ctrl+O)'),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.primary,
                  side: BorderSide(color: theme.colorScheme.primary.withAlpha(150)),
                ),
                onPressed: _openDialog,
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: Text(tr('Öffnen', 'Open')),
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: tr('Einstellungen', 'Settings'),
              icon: const Icon(Icons.settings_outlined),
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
            ),
          ],
        ),
      ),
    );

    final presets = <(GlyphTile, String, String, VoidCallback)>[
      (
        const GlyphTile(glyphs: ['gClef8vb', '6stringTabClef']),
        tr('Gitarre', 'Guitar'),
        tr('Noten und Tabulatur', 'Notation and tab'),
        () => _preset(core.NewPieceKind.guitarTab),
      ),
      (
        const GlyphTile(glyphs: ['gClef8vb']),
        tr('Gitarre', 'Guitar'),
        tr('nur Noten', 'notation only'),
        () => _preset(core.NewPieceKind.guitarNotation),
      ),
      (
        const GlyphTile(glyphs: ['fClef', '4stringTabClef']),
        tr('Bass', 'Bass'),
        tr('Noten und Tabulatur', 'Notation and tab'),
        () => _preset(core.NewPieceKind.bass),
      ),
      (
        const GlyphTile(eighthNote: true, label: 'Am'),
        tr('Leadsheet', 'Lead sheet'),
        tr('Melodie mit Akkorden', 'Melody with chords'),
        () => _preset(core.NewPieceKind.leadSheet),
      ),
    ];

    final examples = <(String, String, String, String)>[
      ('sonntagmorgen.scrivi', 'Sonntagmorgen', tr('Gitarren-Band', 'Guitar band'), tr('5 Spuren', '5 tracks')),
      ('ode_an_die_freude.scrivi', tr('Ode an die Freude', 'Ode to Joy'), tr('Orchester', 'Orchestra'), 'Beethoven'),
      ('wuestenwind.scrivi', 'Wüstenwind', tr('Latin-Jazz', 'Latin jazz'), 'Swing'),
      ('blaue_stunde.scrivi', tr('Blaue Stunde', 'Blue Hour'), tr('Jazz-Leadsheet', 'Jazz lead sheet'), 'Swing'),
    ];

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(32, 8, 32, 40),
      children: [
        _heading(
          context,
          tr('Neues Stück', 'New piece'),
          tr('4/4, C-Dur, ♩ = 100, 16 Takte', '4/4, C major, ♩ = 100, 16 bars'),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _PresetStrip(
              items: [
                for (final (tile, title, sub, onTap) in presets) (tile, title, sub, onTap),
                (
                  const GlyphTile(icon: Icons.tune_rounded),
                  tr('Eigene', 'Custom'),
                  tr('Taktart, Tonart, Tempo', 'Time, key, tempo'),
                  _custom,
                ),
              ],
            ),
            _PresetStrip(
              items: [
                (
                  const GlyphTile(icon: Icons.school_outlined),
                  tr('Arbeitsblatt', 'Worksheet'),
                  tr('Tonleiter, Akkorde, leeres Blatt', 'Scale, chords, blank sheet'),
                  _worksheet,
                ),
              ],
              cellWidth: 220,
            ),
          ],
        ),
        const SizedBox(height: 40),
        _heading(
          context,
          tr('Beispiele', 'Examples'),
          tr(
            'Zum Ausprobieren und Weiterschreiben. Das Beispiel öffnet sich als Entwurf.',
            'To try out and build on. The example opens as a draft.',
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final (asset, title, kind, more) in examples)
              _ExampleCard(asset: asset, title: title, subtitle: '$kind, $more', onTap: () => _example(asset)),
            _ExampleCard(
              asset: 'honeysuckle_rose.scrivi',
              title: tr('Jazz-Klassiker', 'Jazz classics'),
              subtitle: tr(
                '${_classicPieces.length} gemeinfreie Stücke',
                '${_classicPieces.length} public-domain pieces',
              ),
              stacked: true,
              onTap: _classics,
            ),
          ],
        ),
        const SizedBox(height: 40),
        Row(
          children: [
            Expanded(child: _heading(context, tr('Zuletzt geöffnet', 'Recently opened'), null)),
            if (recent.entries.length > 8)
              SizedBox(
                width: 260,
                height: 40,
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: tr('Suchen', 'Search'),
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (recent.loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (recent.entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: EmptyState(
              icon: Icons.history_rounded,
              title: tr('Noch nichts geöffnet', 'Nothing opened yet'),
              text: tr(
                'Lege oben ein neues Stück an oder öffne eine Datei: Scrivi-Dateien, Guitar Pro (.gp, .gpx, .gp5, .gp4, .gp3), MusicXML oder MIDI. Du kannst Dateien auch einfach hierher ziehen.',
                'Create a new piece above or open a file: Scrivi files, Guitar Pro (.gp, .gpx, .gp5, .gp4, .gp3), MusicXML or MIDI. You can also simply drag files here.',
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final cols = (box.maxWidth / 300).floor().clamp(1, 8);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: entries.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 0.95,
                ),
                itemBuilder: (context, i) {
                  final e = entries[i];
                  return _RecentCard(
                    entry: e,
                    recent: recent,
                    onOpen: () => _open(e.path),
                    onMenu: (at) => _menu(e, at),
                  );
                },
              );
            },
          ),
      ],
    );

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.keyO, control: true): _openDialog},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: DropTarget(
              onDragEntered: (_) => setState(() => _dragging = true),
              onDragExited: (_) => setState(() => _dragging = false),
              onDragDone: (d) {
                setState(() => _dragging = false);
                final f = d.files.map((x) => x.path).where(ScoreFiles.isReadable).firstOrNull;
                if (f != null) _open(f);
              },
              child: Stack(
                children: [
                  Column(
                    children: [
                      header,
                      Expanded(child: body),
                    ],
                  ),
                  if (_dragging)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Container(
                          color: theme.colorScheme.primary.withAlpha(30),
                          alignment: Alignment.center,
                          child: Text(tr('Loslassen zum Öffnen', 'Drop to open'), style: theme.textTheme.titleLarge),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _heading(BuildContext context, String title, String? sub) {
  final c = context.scrivi;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 19)),
      if (sub != null) ...[const SizedBox(height: 4), Text(sub, style: TextStyle(color: c.muted, fontSize: 13))],
    ],
  );
}

/// Ein gemeinfreier Klassiker unter `assets/examples/`.
class _Classic {
  const _Classic(this.asset, this.title, this.composer, this.year, {this.piano = false});
  final String asset;
  final String title;
  final String composer;
  final String year;
  final bool piano;

  String style() => piano ? tr('Klavier', 'Piano') : tr('Leadsheet', 'Lead sheet');
}

const _classicPieces = [
  _Classic('i_got_rhythm.scrivi', 'I Got Rhythm', 'George Gershwin', '1930'),
  _Classic('embraceable_you.scrivi', 'Embraceable You', 'George Gershwin', '1930'),
  _Classic('honeysuckle_rose.scrivi', 'Honeysuckle Rose', 'Fats Waller', '1929'),
  _Classic('makin_whoopee.scrivi', "Makin' Whoopee", 'Walter Donaldson', '1928'),
  _Classic('love_me_or_leave_me.scrivi', 'Love Me or Leave Me', 'Walter Donaldson', '1928'),
  _Classic('my_blue_heaven.scrivi', 'My Blue Heaven', 'Walter Donaldson', '1927'),
  _Classic('charleston.scrivi', 'Charleston', 'James P. Johnson', '1923'),
  _Classic('when_the_saints.scrivi', 'When the Saints Go Marching In', 'Traditional', 'New Orleans'),
  _Classic('the_entertainer.scrivi', 'The Entertainer', 'Scott Joplin', '1902', piano: true),
  _Classic('maple_leaf_rag.scrivi', 'Maple Leaf Rag', 'Scott Joplin', '1899', piano: true),
];

/// Vorlagen als eine Leiste: Felder nebeneinander, durch feine Linien getrennt.
class _PresetStrip extends StatelessWidget {
  const _PresetStrip({required this.items, this.cellWidth = 176});
  final List<(GlyphTile, String, String, VoidCallback)> items;
  final double cellWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) VerticalDivider(width: 1, thickness: 1, color: c.line),
              _cell(context, items[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _cell(BuildContext context, (GlyphTile, String, String, VoidCallback) item) {
    final c = context.scrivi;
    final (tile, title, sub, onTap) = item;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: cellWidth,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GlyphTile(
                  glyphs: tile.glyphs,
                  icon: tile.icon,
                  label: tile.label,
                  eighthNote: tile.eighthNote,
                  size: 48,
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  sub,
                  style: TextStyle(color: c.muted, fontSize: 12.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Beispiel mit seiner ersten Notenzeile als Bild. [stacked]: mehrere Stücke (Blätter dahinter).
class _ExampleCard extends StatelessWidget {
  const _ExampleCard({
    required this.asset,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.stacked = false,
  });
  final String asset;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool stacked;

  static const width = 264.0;
  static const paperHeight = 88.0;

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    final paper = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: paperHeight,
        color: Colors.white,
        child: FutureBuilder<ui.Image?>(
          future: ExamplePreviews.firstLine(asset),
          builder: (context, snap) {
            final img = snap.data;
            if (img == null) return const SizedBox.expand();
            return RawImage(image: img, fit: BoxFit.cover, alignment: Alignment.centerLeft);
          },
        ),
      ),
    );
    return SizedBox(
      width: width,
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stacked)
                  SizedBox(
                    height: paperHeight,
                    child: Stack(
                      children: [
                        for (final (dx, a) in const [(12.0, 70), (6.0, 140)])
                          Positioned(
                            left: dx,
                            right: dx,
                            top: 0,
                            height: paperHeight - 12 + dx,
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.white.withAlpha(a),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        Positioned(left: 0, right: 0, top: 12, bottom: 0, child: paper),
                      ],
                    ),
                  )
                else
                  paper,
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    subtitle,
                    style: TextStyle(color: c.muted, fontSize: 12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.entry, required this.recent, required this.onOpen, required this.onMenu});
  final RecentEntry entry;
  final RecentFiles recent;
  final VoidCallback onOpen;
  final void Function(Offset) onMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    final theme = Theme.of(context);
    final exists = recent.exists(entry);
    final where = entry.draft
        ? tr('nicht gespeichert', 'not saved')
        : (exists ? p.basename(p.dirname(entry.path)) : tr('Datei nicht gefunden', 'File not found'));
    return Opacity(
      opacity: exists ? 1 : 0.5,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: exists ? onOpen : null,
          onSecondaryTapDown: (d) => onMenu(d.globalPosition),
          onLongPress: () {
            final box = context.findRenderObject() as RenderBox?;
            onMenu(box == null ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero)));
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  color: Colors.white,
                  child: !exists
                      ? const Center(child: Icon(Icons.help_outline, color: Colors.black26, size: 40))
                      : FutureBuilder(
                          future: recent.thumbnails.forPiece(entry),
                          builder: (context, snap) {
                            final f = snap.data;
                            if (f == null) {
                              return const Center(
                                child: Icon(Icons.music_note_outlined, color: Colors.black26, size: 40),
                              );
                            }
                            return Image.file(
                              f,
                              fit: BoxFit.cover,
                              alignment: Alignment.topCenter,
                              filterQuality: FilterQuality.medium,
                            );
                          },
                        ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w500),
                          ),
                        ),
                        if (entry.draft) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              tr('Entwurf', 'Draft'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: theme.colorScheme.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.artist.isEmpty ? where : '${entry.artist}, $where',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: c.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
