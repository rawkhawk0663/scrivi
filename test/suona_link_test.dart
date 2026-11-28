import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scrivi/core/files/suona_link.dart';

void main() {
  test('An Suona: gleiche Datei, gleiche Kennung; Paket liegt als JSON im Eingang', () async {
    expect(SuonaLink.idFor('/a/b.scrivi'), SuonaLink.idFor('/a/b.scrivi'));
    expect(SuonaLink.idFor('/a/b.scrivi'), isNot(SuonaLink.idFor('/a/c.scrivi')));
    final dir = await Directory.systemTemp.createTemp('suona-eingang');
    await SuonaLink.send({
      'format': 'scrivi-suona',
      'version': 1,
      'id': 'x1',
      'title': 'T',
      'chords': [],
      'notes': [],
    }, into: dir);
    final f = File('${dir.path}/x1.json');
    expect((jsonDecode(f.readAsStringSync()) as Map)['title'], 'T');
    expect(dir.listSync().length, 1);
    dir.deleteSync(recursive: true);
  });
}
