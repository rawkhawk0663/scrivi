import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:scrivi/core/files/volti_link.dart';

void main() {
  test('An Volti senden: Paket mit PDF und Angaben; neue Fassung ersetzt die alte', () async {
    final dir = Directory.systemTemp.createTempSync('volti_eingang');
    addTearDown(() => dir.deleteSync(recursive: true));
    Future<void> send(String title, String content) => VoltiLink.send(
      id: 'abc',
      pdf: Uint8List.fromList(utf8.encode(content)),
      title: title,
      source: '/noten/Lied.scrivi',
      artist: 'Band',
      key: 'G-Dur',
      tempo: 96.4,
      beats: 4,
      into: dir,
    );
    await send('Sonntagmorgen', '%PDF eins');
    final pkg = Directory(p.join(dir.path, 'abc'));
    final j = jsonDecode(File(p.join(pkg.path, VoltiLink.packageFile)).readAsStringSync()) as Map;
    expect(j['format'], 'scrivi-volti');
    expect(j['id'], 'abc');
    expect(j['title'], 'Sonntagmorgen');
    expect(j['tempo'], 96);
    expect(j['source'], '/noten/Lied.scrivi');
    expect(File(p.join(pkg.path, j['pdf'] as String)).readAsStringSync(), '%PDF eins');
    // Umbenannt und neu gesendet: nur ein PDF im Paket
    await send('Sonntagabend', '%PDF zwei');
    final pdfs = pkg.listSync().where((f) => f.path.endsWith('.pdf')).toList();
    expect(pdfs, hasLength(1));
    expect(p.basename(pdfs.single.path), 'Sonntagabend.pdf');
    expect(pkg.listSync().where((f) => f.path.endsWith('.neu')), isEmpty);
    expect(VoltiLink.newId(), hasLength(16));
  });

  test('Android: Paket als ZIP mit <Kennung>/… darin', () async {
    final dir = Directory.systemTemp.createTempSync('volti_zip');
    addTearDown(() => dir.deleteSync(recursive: true));
    await VoltiLink.send(
      id: 'k9',
      pdf: Uint8List.fromList(utf8.encode('%PDF')),
      title: 'Lied',
      source: '/x/Lied.scrivi',
      audio: Uint8List.fromList([1, 2, 3]),
      audioHash: 'h',
      marks: const [
        [0, 1, 0, 0.1, 0.1, 0.2, 0.1],
      ],
      into: dir,
    );
    final zip = await VoltiLink.zipPackage(dir, 'k9', 'Lied');
    final names = ZipDecoder().decodeBytes(File(zip).readAsBytesSync()).files.map((f) => f.name).toSet();
    expect(names, {'k9/Lied.pdf', 'k9/klang.wav', 'k9/scrivi.json'});
    final json = jsonDecode(File(p.join(dir.path, 'k9', 'scrivi.json')).readAsStringSync()) as Map;
    expect(json['audio'], 'klang.wav');
    expect(json['marks'], hasLength(1));
  });
}
