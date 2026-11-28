import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'app/device_settings.dart';
import 'app/error_log.dart';
import 'app/l10n.dart';
import 'app/single_instance.dart';
import 'app/theme.dart';
import 'app/touch_keyboard.dart';
import 'app/updater.dart';
import 'app/window_buttons.dart';
import 'core/files/recent_files.dart';
import 'core/files/score_files.dart';
import 'features/start/start_screen.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // Beim Start mitgegebene Datei (Doppelklick auf eine .scrivi-Datei, „In Scrivi bearbeiten“ aus Volti).
  var initialFile = args.where((a) => ScoreFiles.isReadable(a) && File(a).existsSync()).firstOrNull;
  // Läuft Scrivi schon, öffnet das laufende die Datei; dieser Start endet hier.
  if (initialFile != null && await SingleInstance.handOver(initialFile)) exit(0);
  unawaited(SingleInstance.listen());
  // Android: über den Link aus Volti gestartet
  final link = await SingleInstance.initialLink();
  if (link != null && File(link).existsSync()) initialFile ??= link;
  // Scrivis eigener Datenordner (Einstellungen, Fehlerprotokoll, Zuletzt geöffnet, Entwürfe).
  final support = (await getApplicationSupportDirectory()).path;
  // Fehler in eine Datei schreiben (Einstellungen → Über Scrivi → Fehlerprotokoll).
  ErrorLog.install(support);
  _registerFontLicenses();
  // Windows: eigene Fensterknöpfe statt der Titelleiste, maximiert.
  await prepareWindow();
  // Windows: Bildschirmtastatur beim Antippen von Textfeldern (Tablet-Modus).
  TouchKeyboard.install();
  final settings = await DeviceSettings.load(support);
  L10n.language.value = settings.effectiveLanguage;
  // Zuletzt geöffnete Stücke und Entwürfe (wird im Hintergrund eingelesen).
  final recent = RecentFiles(support);
  recent.init();
  // Nach einem Update: alte, beiseitegeschobene Programmdateien wegräumen.
  Future<void>.delayed(const Duration(seconds: 5), Updater.cleanUp);
  runApp(ScriviApp(settings: settings, recent: recent, initialFile: initialFile));
}

class ScriviApp extends StatelessWidget {
  const ScriviApp({super.key, required this.settings, required this.recent, this.initialFile});
  final DeviceSettings settings;
  final RecentFiles recent;
  final String? initialFile;

  @override
  Widget build(BuildContext context) {
    return SettingsScope(
      settings: settings,
      child: RecentScope(
        recent: recent,
        child: ListenableBuilder(
          listenable: Listenable.merge([settings.themeMode, L10n.language]),
          builder: (context, home) => MaterialApp(
            title: 'Scrivi',
            debugShowCheckedModeBanner: false,
            theme: buildScriviTheme(Brightness.light),
            darkTheme: buildScriviTheme(Brightness.dark),
            themeMode: settings.themeMode.value,
            // Eingebaute Texte (Kopieren/Einfügen, Lizenzen …) in der Sprache der App,
            // Deutsch in Schweizer Schreibweise.
            locale: L10n.language.value.locale,
            supportedLocales: const [Locale('de', 'CH'), Locale('de'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => WindowButtonsOverlay(child: child ?? const SizedBox.shrink()),
            home: home,
          ),
          child: StartScreen(initialFile: initialFile),
        ),
      ),
    );
  }
}

/// Lizenzen der Schriften, die Scrivi mitbringt (Über Scrivi → Lizenzen).
void _registerFontLicenses() {
  const fonts = {
    'Bravura': 'OFL-Bravura.txt',
    'Petaluma': 'OFL-Petaluma.txt',
    'IBM Plex Sans': 'OFL-IBMPlexSans.txt',
    'Sora': 'OFL-Sora.txt',
    'EB Garamond': 'OFL-EBGaramond.txt',
    'Kalam': 'OFL-Kalam.txt',
  };
  LicenseRegistry.addLicense(() async* {
    for (final e in fonts.entries) {
      try {
        yield LicenseEntryWithLineBreaks([e.key], await rootBundle.loadString('assets/fonts/${e.value}'));
      } catch (_) {}
    }
    // Klangsammlung: FreePats (CC0, GPL mit Ausnahme) und FluidR3 Mono (MIT)
    try {
      yield LicenseEntryWithLineBreaks([
        'FreePats',
        'FluidR3 Mono',
      ], await rootBundle.loadString('assets/sounds/LIZENZEN.txt'));
    } catch (_) {}
  });
}
