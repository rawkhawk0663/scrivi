import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/error_log.dart';
import '../../app/key_bindings.dart';
import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../core/files/score_files.dart';
import '../../widgets/visuals.dart';
import '../score/tools.dart';

/// Eine Aktion in der Liste: Kennung, Name und Gruppe.
class _Action {
  const _Action(this.id, this.name, this.group);
  final String id;
  final String name;
  final String group;
}

/// Einstellungen → Tastenkürzel: Belegung wählen, einzelne Tasten ändern, exportieren und importieren.
class KeysPage extends StatefulWidget {
  const KeysPage({super.key});

  @override
  State<KeysPage> createState() => _KeysPageState();
}

class _KeysPageState extends State<KeysPage> {
  final _search = TextEditingController();
  KeyBindings get _keys => KeyBindings.instance;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Alle Aktionen: Befehle zuerst, dann die Werkzeuge nach Gruppen.
  List<_Action> get _actions {
    final groups = {
      'file': tr('Datei und Reiter', 'File and tabs'),
      'edit': tr('Bearbeiten', 'Edit'),
      'view': tr('Ansicht', 'View'),
      'play': tr('Abspielen', 'Playback'),
      'move': tr('Cursor', 'Cursor'),
      'notes': ToolGroup.notes.label,
    };
    final out = <_Action>[
      for (final e in KeyBindings.commands.entries) _Action(e.key, tr(e.value.$1, e.value.$2), groups[e.value.$3]!),
    ];
    final seen = {for (final a in out) a.id};
    for (final g in ToolGroup.values) {
      for (final t in allTools.where((t) => t.group == g)) {
        if (seen.add(t.id)) out.add(_Action(t.id, t.name, g.label));
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Tastenkürzel', 'Keyboard shortcuts')),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.file_download_outlined),
            label: Text(tr('Importieren …', 'Import …')),
            onPressed: _import,
          ),
          TextButton.icon(
            icon: const Icon(Icons.file_upload_outlined),
            label: Text(tr('Exportieren …', 'Export …')),
            onPressed: _export,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListenableBuilder(
        listenable: _keys,
        builder: (context, _) {
          final q = _search.text.trim().toLowerCase();
          final actions = _actions.where((a) {
            if (q.isEmpty) return true;
            final keys = _keys.combosOf(a.id).map((k) => k.label.toLowerCase()).join(' ');
            return a.name.toLowerCase().contains(q) || a.group.toLowerCase().contains(q) || keys.contains(q);
          }).toList();
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                children: [
                  SectionCard(
                    title: tr('Belegung', 'Layout'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: [
                            for (final pr in KeyBindings.presets) ButtonSegment(value: pr.id, label: Text(pr.name)),
                          ],
                          selected: {_keys.preset},
                          onSelectionChanged: (v) => _keys.setPreset(v.first),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          tr(
                            'Die Belegung gilt für das Schreiben in Scrivi. Eigene Änderungen kommen darüber und '
                                'bleiben auch beim Wechsel der Belegung. Immer gleich: Ziffern der oberen Reihe für Bünde '
                                'und die Buchstaben A–H für Töne, solange keine Aktion sie belegt; Esc hebt die Auswahl auf.',
                            'The layout applies to writing in Scrivi. Your own changes go on top and stay when you '
                                'switch layouts. Always the same: the top-row digits for frets and the letters A–H for '
                                'notes, as long as no action uses them; Esc clears the selection.',
                          ),
                          style: TextStyle(color: c.muted, fontSize: 13),
                        ),
                        if (_keys.hasCustom) ...[
                          const SizedBox(height: 8),
                          TextButton.icon(
                            icon: const Icon(Icons.restart_alt_rounded),
                            label: Text(tr('Eigene Änderungen zurücksetzen', 'Reset your own changes')),
                            onPressed: _keys.resetAll,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: tr('Aktion oder Taste suchen …', 'Search action or key …'),
                      prefixIcon: const Icon(Icons.search, size: 18),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i == 0 || actions[i].group != actions[i - 1].group)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
                        child: Text(
                          actions[i].group.toUpperCase(),
                          style: TextStyle(fontSize: 12, letterSpacing: 1.1, color: c.muted),
                        ),
                      ),
                    _row(context, actions[i]),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _row(BuildContext context, _Action a) {
    final combos = _keys.combosOf(a.id);
    final own = _keys.custom.containsKey(a.id);
    return Material(
      color: Colors.transparent,
      child: ListTile(
        dense: true,
        title: Text(a.name),
        trailing: Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final k in combos)
              InputChip(
                label: Text(k.label),
                onDeleted: () => _keys.setCombos(a.id, combos.where((x) => x != k).toList()),
                deleteButtonTooltipMessage: tr('Taste entfernen', 'Remove key'),
              ),
            IconButton(
              tooltip: tr('Taste hinzufügen', 'Add key'),
              icon: const Icon(Icons.add_rounded, size: 20),
              onPressed: () => _record(a),
            ),
            if (own)
              IconButton(
                tooltip: tr('Wie die Belegung', 'As in the layout'),
                icon: const Icon(Icons.undo_rounded, size: 18),
                onPressed: () => _keys.resetAction(a.id),
              ),
          ],
        ),
      ),
    );
  }

  /// Neue Taste aufnehmen: die nächste gedrückte Kombination.
  Future<void> _record(_Action a) async {
    final combo = await showDialog<KeyCombo>(
      context: context,
      builder: (_) => _RecordDialog(action: a),
    );
    if (combo == null) return;
    final combos = _keys.combosOf(a.id);
    if (combos.contains(combo)) return;
    _keys.setCombos(a.id, [...combos, combo]);
  }

  // ───────────────────────── Weitergeben ─────────────────────────

  Future<void> _export() async {
    final messenger = ScaffoldMessenger.of(context);
    const name = 'Scrivi-Tastenkuerzel.json';
    final text = _keys.export();
    try {
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        final loc = await getSaveLocation(
          suggestedName: name,
          acceptedTypeGroups: [
            XTypeGroup(label: tr('Tastenkürzel', 'Keyboard shortcuts'), extensions: const ['json']),
          ],
          confirmButtonText: tr('Speichern', 'Save'),
        );
        if (loc == null) return;
        final path = loc.path.toLowerCase().endsWith('.json') ? loc.path : '${loc.path}.json';
        await ScoreFiles.writeAtomic(path, utf8.encode(text));
        messenger.showSnackBar(
          SnackBar(content: Text(tr('Gespeichert: ${p.basename(path)}', 'Saved: ${p.basename(path)}'))),
        );
      } else {
        // Android: zum Weitergeben teilen (z. B. an sich selbst per Mail oder in einen Cloud-Ordner)
        final dir = await getTemporaryDirectory();
        final path = p.join(dir.path, name);
        await File(path).writeAsString(text);
        await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: 'application/json')]));
      }
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Tastenkürzel exportieren');
      messenger.showSnackBar(SnackBar(content: Text(tr('Exportieren ging nicht.', 'Export failed.'))));
    }
  }

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(label: tr('Tastenkürzel', 'Keyboard shortcuts'), extensions: const ['json']),
      ],
    );
    if (file == null) return;
    try {
      final text = await file.readAsString();
      if (!KeyBindings.looksLike(text)) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              tr('Das ist keine Datei mit Tastenkürzeln von Scrivi.', 'This is not a Scrivi keyboard shortcut file.'),
            ),
          ),
        );
        return;
      }
      _keys.adopt(KeyBindings.fromJson(jsonDecode(text)));
      messenger.showSnackBar(SnackBar(content: Text(tr('Tastenkürzel übernommen.', 'Keyboard shortcuts imported.'))));
    } catch (e, st) {
      ErrorLog.record(e, st, where: 'Tastenkürzel importieren');
      messenger.showSnackBar(SnackBar(content: Text(tr('Importieren ging nicht.', 'Import failed.'))));
    }
  }
}

/// Wartet auf eine Tastenkombination und zeigt, wem sie bisher gehört.
class _RecordDialog extends StatefulWidget {
  const _RecordDialog({required this.action});
  final _Action action;

  @override
  State<_RecordDialog> createState() => _RecordDialogState();
}

class _RecordDialogState extends State<_RecordDialog> {
  final _focus = FocusNode();
  KeyCombo? _combo;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  static final _modifiers = {
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.scrivi;
    final owner = _combo == null ? null : KeyBindings.instance.owner(_combo!, except: widget.action.id);
    String? ownerName;
    if (owner != null) {
      final cmd = KeyBindings.commands[owner];
      ownerName = cmd != null ? tr(cmd.$1, cmd.$2) : allTools.where((t) => t.id == owner).firstOrNull?.name ?? owner;
    }
    return AlertDialog(
      title: Text(widget.action.name),
      content: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: (node, e) {
          if (e is! KeyDownEvent || _modifiers.contains(e.logicalKey)) return KeyEventResult.handled;
          final combo = KeyCombo.fromEvent(e);
          if (combo != null) setState(() => _combo = combo);
          return KeyEventResult.handled;
        },
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr(
                  'Drücke die gewünschte Taste (mit Strg, Umschalt oder Alt).',
                  'Press the key you want (with Ctrl, Shift or Alt).',
                ),
                style: TextStyle(color: c.muted),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(_combo?.label ?? '…', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
              ),
              if (ownerName != null) ...[
                const SizedBox(height: 12),
                Text(
                  tr(
                    'Diese Taste hat bisher „$ownerName“. Dort wird sie entfernt.',
                    'This key currently belongs to “$ownerName”. It will be removed there.',
                  ),
                  style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Abbrechen', 'Cancel'))),
        FilledButton(
          onPressed: _combo == null ? null : () => Navigator.pop(context, _combo),
          child: Text(tr('Übernehmen', 'Use')),
        ),
      ],
    );
  }
}
