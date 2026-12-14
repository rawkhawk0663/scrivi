import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../app/device_settings.dart';
import '../../app/l10n.dart';
import '../../app/sounds.dart';
import '../../app/theme.dart';
import '../../app/version.dart';
import '../../widgets/visuals.dart';
import 'about_page.dart';
import 'help_dialog.dart';
import 'keys_page.dart';

/// Einstellungen: Darstellung, Sprache und „Über Scrivi“.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = SettingsScope.of(context);
    final c = context.scrivi;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Einstellungen', 'Settings'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
            children: [
              SectionCard(
                title: tr('Darstellung', 'Appearance'),
                child: ValueListenableBuilder(
                  valueListenable: s.themeMode,
                  builder: (context, mode, _) => SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: const Icon(Icons.dark_mode_outlined),
                        label: Text(tr('Dunkel', 'Dark')),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: const Icon(Icons.light_mode_outlined),
                        label: Text(tr('Hell', 'Light')),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: const Icon(Icons.brightness_auto_outlined),
                        label: Text(tr('Wie das System', 'Like the system')),
                      ),
                    ],
                    selected: {mode},
                    onSelectionChanged: (v) => s.setThemeMode(v.first),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SectionCard(
                // Absichtlich zweisprachig: So findet man es auch in der falschen Sprache.
                title: 'Sprache · Language',
                child: ValueListenableBuilder(
                  valueListenable: s.language,
                  builder: (context, lang, _) => SegmentedButton<AppLanguage?>(
                    showSelectedIcon: false,
                    segments: [
                      for (final l in AppLanguage.values) ButtonSegment(value: l, label: Text(l.label)),
                      ButtonSegment(value: null, label: Text(tr('Wie das System', 'Like the system'))),
                    ],
                    selected: {lang},
                    onSelectionChanged: (v) => s.setLanguage(v.first),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SectionCard(
                title: tr('Klänge', 'Sounds'),
                child: ValueListenableBuilder(
                  valueListenable: s.soundFont,
                  builder: (context, path, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        path == null
                            ? tr(
                                'Scrivi spielt mit der mitgelieferten Klangsammlung. Eine eigene Klangsammlung (SF2-Datei) '
                                    'kommt darüber: Was sie enthält, klingt von dort, alles andere wie bisher.',
                                'Scrivi plays with its built-in sound collection. Your own sound collection (SF2 file) '
                                    'goes on top: what it contains sounds from there, everything else as before.',
                              )
                            : tr(
                                'Eigene Klangsammlung: ${p.basename(path)}',
                                'Own sound collection: ${p.basename(path)}',
                              ),
                        style: TextStyle(color: path == null ? c.muted : null),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.library_music_outlined),
                            label: Text(
                              path == null
                                  ? tr('Eigene Klangsammlung wählen …', 'Choose own sound collection …')
                                  : tr('Andere wählen …', 'Choose another …'),
                            ),
                            onPressed: () => _chooseSoundFont(context, s),
                          ),
                          if (path != null)
                            TextButton(
                              onPressed: () => s.setSoundFont(null),
                              child: Text(tr('Nur die mitgelieferte', 'Built-in only')),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.keyboard_outlined, size: 32),
                  title: Text(tr('Tastenkürzel', 'Keyboard shortcuts')),
                  subtitle: Text(
                    tr(
                      'Belegung wählen (Scrivi, Sibelius, Guitar Pro 7), eigene Tasten, exportieren und importieren',
                      'Choose a layout (Scrivi, Sibelius, Guitar Pro 7), your own keys, export and import',
                    ),
                    style: TextStyle(color: c.muted),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const KeysPage())),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.menu_book_outlined, size: 32),
                  title: Text(tr('Kurzanleitung', 'Quick guide')),
                  subtitle: Text(
                    tr('Die wichtigsten Wege in sechs Seiten', 'The main steps in six pages'),
                    style: TextStyle(color: c.muted),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showHelpDialog(context),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: ListTile(
                  leading: const ScriviMark(size: 38),
                  title: Text(tr('Über Scrivi', 'About Scrivi')),
                  subtitle: Text(
                    tr('Version $scriviVersion · Updates · Lizenzen', 'Version $scriviVersion · Updates · Licences'),
                    style: TextStyle(color: c.muted),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AboutPage())),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseSoundFont(BuildContext context, DeviceSettings s) async {
    final messenger = ScaffoldMessenger.of(context);
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(label: tr('Klangsammlung', 'Sound collection'), extensions: const ['sf2']),
      ],
    );
    if (file == null) return;
    final count = await Sounds.check(file.path);
    if (count == 0) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Diese Datei lässt sich nicht als Klangsammlung lesen (nur SF2).',
              'This file cannot be read as a sound collection (SF2 only).',
            ),
          ),
        ),
      );
      return;
    }
    await s.setSoundFont(file.path);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          tr(
            '${p.basename(file.path)}: $count Klänge. Gilt ab dem nächsten Abspielen.',
            '${p.basename(file.path)}: $count sounds. Used from the next playback.',
          ),
        ),
      ),
    );
  }
}
