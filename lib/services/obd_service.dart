import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import '../models/dtc_code.dart';

class ObdService {
  static final ObdService _instance = ObdService._internal();
  factory ObdService() => _instance;
  ObdService._internal();

  BluetoothConnection? _connection;
  bool get isConnected => _connection != null && _connection!.isConnected;
  String connectedDeviceName = '';

  final StringBuffer _rxBuffer = StringBuffer();
  Completer<String>? _responseCompleter;
  Map<String, dynamic> _codesDb = {};

  Future<void> loadDatabase() async {
    if (_codesDb.isNotEmpty) return;
    final raw = await rootBundle.loadString('assets/codes_ar.json');
    _codesDb = json.decode(raw);
  }

  Future<List<BluetoothDevice>> getPairedDevices() async {
    return await FlutterBluetoothSerial.instance.getBondedDevices();
  }

  Future<bool> connect(BluetoothDevice device) async {
    try {
      await loadDatabase();
      _connection = await BluetoothConnection.toAddress(device.address);
      connectedDeviceName = device.name ?? device.address;

      _connection!.input!.listen(
        (Uint8List data) {
          final chunk = ascii.decode(data, allowInvalid: true);
          _rxBuffer.write(chunk);
          if (chunk.contains('>')) {
            final res = _rxBuffer.toString().replaceAll('>', '').trim();
            _rxBuffer.clear();
            _responseCompleter?.complete(res);
            _responseCompleter = null;
          }
        },
        onDone: () => disconnect(),
      );

      await sendCommand('ATZ', timeoutMs: 2500);
      await sendCommand('ATE0');
      await sendCommand('ATL0');
      await sendCommand('ATS0');
      await sendCommand('ATH0');
      await sendCommand('ATSP0');
      return true;
    } catch (e) {
      disconnect();
      return false;
    }
  }

  Future<void> disconnect() async {
    await _connection?.close();
    _connection = null;
    connectedDeviceName = '';
  }

  Future<String> sendCommand(String cmd, {int timeoutMs = 2000}) async {
    if (!isConnected) return 'NOT_CONNECTED';
    _rxBuffer.clear();
    _responseCompleter = Completer<String>();
    _connection!.output.add(Uint8List.fromList(utf8.encode('$cmd\r')));
    await _connection!.output.allSent;

    try {
      return await _responseCompleter!.future
          .timeout(Duration(milliseconds: timeoutMs));
    } catch (_) {
      return 'TIMEOUT';
    }
  }

  Future<List<DtcCode>> readEngineDtcs() async {
    await sendCommand('ATSH7E0');
    final raw = await sendCommand('03', timeoutMs: 3000);
    return _parseDtcs(raw);
  }

  Future<bool> clearDtcs() async {
    final res = await sendCommand('04', timeoutMs: 3000);
    return res.contains('44') || res.contains('OK');
  }

  Future<List<DtcCode>> readModuleDtcs(String header, String cmd) async {
    await sendCommand('ATSH$header');
    final raw = await sendCommand(cmd, timeoutMs: 3500);
    await sendCommand('ATSH7E0');
    return _parseDtcs(raw);
  }

  Future<int> readRpm() async {
    final res = await sendCommand('010C');
    final clean = res.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (clean.length >= 8 && clean.contains('410C')) {
      final idx = clean.indexOf('410C') + 4;
      if (clean.length >= idx + 4) {
        final a = int.parse(clean.substring(idx, idx + 2), radix: 16);
        final b = int.parse(clean.substring(idx + 2, idx + 4), radix: 16);
        return ((a * 256) + b) ~/ 4;
      }
    }
    return 0;
  }

  Future<int> readSpeed() async {
    final res = await sendCommand('010D');
    final clean = res.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (clean.contains('410D')) {
      final idx = clean.indexOf('410D') + 4;
      if (clean.length >= idx + 2) {
        return int.parse(clean.substring(idx, idx + 2), radix: 16);
      }
    }
    return 0;
  }

  Future<int> readCoolantTemp() async {
    final res = await sendCommand('0105');
    final clean = res.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (clean.contains('4105')) {
      final idx = clean.indexOf('4105') + 4;
      if (clean.length >= idx + 2) {
        return int.parse(clean.substring(idx, idx + 2), radix: 16) - 40;
      }
    }
    return 0;
  }

  Future<String> readVoltage() async {
    final res = await sendCommand('ATRV');
    return res.contains('V') ? res : '0.0V';
  }

  Future<String> readVin() async {
    return await sendCommand('0902', timeoutMs: 3000);
  }

  List<DtcCode> _parseDtcs(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (clean.isEmpty ||
        raw.contains('NO DATA') ||
        raw.contains('ERROR') ||
        raw.contains('TIMEOUT')) {
      return [];
    }

    final List<DtcCode> results = [];
    String data = clean.startsWith('43') ? clean.substring(2) : clean;

    for (int i = 0; i + 4 <= data.length; i += 4) {
      final chunk = data.substring(i, i + 4);
      if (chunk == '0000') continue;

      final firstNibble = int.parse(chunk[0], radix: 16);
      const prefixes = ['P', 'C', 'B', 'U'];
      final type = prefixes[(firstNibble >> 2) & 0x03];
      final digit1 = firstNibble & 0x03;
      final code = '$type$digit1${chunk.substring(1)}'.toUpperCase();

      results.add(DtcCode.fromMap(code, _codesDb[code]));
    }
    return results;
  }
}
