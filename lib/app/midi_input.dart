import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';

/// MIDI-Keyboard (über USB oder als MIDI-Gerät des Systems): gespielte Tasten als MIDI-Tonnummern.
///
/// Eine gemeinsame Verbindung für alle Reiter (`use`/`done` zählen mit). Verbunden wird mit allen
/// angeschlossenen Geräten; kommt eines dazu oder geht eines weg, wird neu verbunden.
class MidiInput {
  MidiInput._();
  static final instance = MidiInput._();

  final _notes = StreamController<int>.broadcast();

  /// Angeschlagene Tasten (Note-on mit Anschlag über 0).
  Stream<int> get notes => _notes.stream;

  /// Namen der verbundenen Geräte (leer = keines gefunden).
  final devices = ValueNotifier<List<String>>(const []);

  MidiCommand? _cmd;
  StreamSubscription<Object?>? _packets;
  StreamSubscription<Object?>? _setup;
  int _users = 0;
  final _connected = <String>{};

  /// Einschalten; false, wenn MIDI auf diesem Gerät nicht geht.
  Future<bool> use() async {
    _users++;
    if (_cmd != null) return true;
    try {
      final cmd = MidiCommand();
      _cmd = cmd;
      _packets = cmd.onMidiPacketReceived?.listen((p) => _onData(p.data));
      _setup = cmd.onMidiSetupChanged?.listen((_) => unawaited(_connectAll()));
      await _connectAll();
      return true;
    } catch (_) {
      await _close();
      _users = 0;
      return false;
    }
  }

  Future<void> done() async {
    if (_users > 0) _users--;
    if (_users == 0) await _close();
  }

  Future<void> _connectAll() async {
    final cmd = _cmd;
    if (cmd == null) return;
    try {
      final list = await cmd.devices ?? const <MidiDevice>[];
      final names = <String>[];
      for (final d in list) {
        // Nur echte Geräte mit Ausgang (Tasten → Scrivi), nicht das eigene virtuelle Gerät
        if (d.type == MidiDeviceType.ownVirtual || d.type == MidiDeviceType.ble) continue;
        if (d.outputPorts.isEmpty && d.inputPorts.isNotEmpty) continue;
        if (!d.connected && !_connected.contains(d.id)) {
          try {
            await cmd.connectToDevice(d, awaitConnectionTimeout: const Duration(seconds: 5));
            _connected.add(d.id);
          } catch (_) {
            continue;
          }
        }
        names.add(d.name);
      }
      devices.value = names;
    } catch (_) {
      devices.value = const [];
    }
  }

  void _onData(Uint8List? data) {
    if (data == null || data.length < 3) return;
    final status = data[0] & 0xF0;
    if (status == 0x90 && data[2] > 0) _notes.add(data[1] & 0x7F);
  }

  Future<void> _close() async {
    await _packets?.cancel();
    await _setup?.cancel();
    _packets = null;
    _setup = null;
    final cmd = _cmd;
    _cmd = null;
    _connected.clear();
    devices.value = const [];
    if (cmd == null) return;
    try {
      for (final d in await cmd.devices ?? const <MidiDevice>[]) {
        if (d.connected) cmd.disconnectDevice(d);
      }
    } catch (_) {}
  }
}
