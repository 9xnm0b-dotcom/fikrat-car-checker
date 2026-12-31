import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart' as classic;
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as ble;
import '../models/dtc_code.dart';
import 'ota_service.dart';

class AntiScamResult {
  final int kmSinceClear;
  final int minutesSinceClear;
  final bool suspicious;
  final String message;

  AntiScamResult({
    required this.kmSinceClear,
    required this.minutesSinceClear,
    required this.suspicious,
    required this.message,
  });
}

class ObdService {
  static final ObdService _instance = ObdService._internal();
  factory ObdService() => _instance;
  ObdService._internal();

  // Bluetooth Classic (2.0 / 3.0)
  classic.BluetoothConnection? _classicConn;

  // Bluetooth Low Energy (BLE 4.0 / 5.0)
  ble.BluetoothDevice? _bleDevice;
  ble.BluetoothCharacteristic? _bleWriteChar;
  ble.BluetoothCharacteristic? _bleNotifyChar;
  StreamSubscription? _bleSub;

  // Wi-Fi (TCP/IP)
  Socket? _wifiSocket;
  StreamSubscription? _wifiSub;

  bool isBleMode = false;
  bool isWifiMode = false;
  bool demoMode = false;

  bool get isConnected =>
      demoMode ||
      (_classicConn != null && _classicConn!.isConnected) ||
      (_bleDevice != null && _bleWriteChar != null) ||
      (_wifiSocket != null);

  String connectedDeviceName = '';

  final StringBuffer _rxBuffer = StringBuffer();
  Completer<String>? _responseCompleter;
  Map<String, dynamic> _codesDb = {};
  final Random _rng = Random();

  Future<void> loadDatabase() async {
    final cached = await OtaService.getCachedCodes();
    if (cached != null && cached.isNotEmpty) {
      _codesDb = json.decode(cached);
      return;
    }
    final raw = await rootBundle.loadString('assets/codes_ar.json');
    _codesDb = json.decode(raw);
  }

  Future<void> refreshDatabaseFromOta() async {
    final ok = await OtaService.syncDatabases();
    if (ok) {
      final cached = await OtaService.getCachedCodes();
      if (cached != null) _codesDb = json.decode(cached);
    }
  }

  Future<List<classic.BluetoothDevice>> getPairedDevices() async {
    return await classic.FlutterBluetoothSerial.instance.getBondedDevices();
  }

  Future<List<ble.ScanResult>> scanBleDevices({int seconds = 5}) async {
    final List<ble.ScanResult> found = [];
    final sub = ble.FlutterBluePlus.onScanResults.listen((results) {
      found
        ..clear()
        ..addAll(results);
    });
    await ble.FlutterBluePlus.startScan(timeout: Duration(seconds: seconds));
    await Future.delayed(Duration(seconds: seconds));
    await ble.FlutterBluePlus.stopScan();
    await sub.cancel();
    return found;
  }

  // --- الاتصال عبر Bluetooth Classic ---
  Future<bool> connect(classic.BluetoothDevice device) async {
    await disconnect();
    demoMode = false;
    isBleMode = false;
    isWifiMode = false;
    try {
      await loadDatabase();
      _classicConn = await classic.BluetoothConnection.toAddress(device.address);
      connectedDeviceName = '${device.name ?? device.address} (Classic)';

      _classicConn!.input!.listen(
        (Uint8List data) => _handleIncoming(data),
        onDone: () => disconnect(),
      );

      await _initElm327();
      return true;
    } catch (_) {
      await disconnect();
      return false;
    }
  }

  // --- الاتصال عبر Bluetooth BLE (4.0 / 5.0) ---
  Future<bool> connectBle(ble.BluetoothDevice device) async {
    await disconnect();
    demoMode = false;
    isBleMode = true;
    isWifiMode = false;
    try {
      await loadDatabase();
      await device.connect(timeout: const Duration(seconds: 10));
      _bleDevice = device;
      connectedDeviceName =
          '${device.platformName.isNotEmpty ? device.platformName : device.remoteId.str} (BLE)';

      final services = await device.discoverServices();
      for (final s in services) {
        for (final c in s.characteristics) {
          if (c.properties.write || c.properties.writeWithoutResponse) {
            _bleWriteChar ??= c;
          }
          if (c.properties.notify || c.properties.indicate) {
            _bleNotifyChar ??= c;
          }
        }
      }

      if (_bleWriteChar == null || _bleNotifyChar == null) {
        await disconnect();
        return false;
      }

      await _bleNotifyChar!.setNotifyValue(true);
      _bleSub = _bleNotifyChar!.onValueReceived.listen(
        (data) => _handleIncoming(Uint8List.fromList(data)),
      );

      await _initElm327();
      return true;
    } catch (_) {
      await disconnect();
      return false;
    }
  }

  // --- الاتصال عبر Wi-Fi (TCP/IP) ---
  Future<bool> connectWifi({String? host, int? port}) async {
    await disconnect();
    demoMode = false;
    isBleMode = false;
    isWifiMode = true;

    final List targets = [
      if (host != null && port != null) {'host': host, 'port': port},
      {'host': '192.168.0.10', 'port': 35000},
      {'host': '192.168.1.10', 'port': 35000},
      {'host': '192.168.0.10', 'port': 23},
    ];

    try {
      await loadDatabase();
      for (final t in targets) {
        try {
          _wifiSocket = await Socket.connect(
            t['host'] as String,
            t['port'] as int,
            timeout: const Duration(milliseconds: 1800),
          );
          connectedDeviceName = 'Wi-Fi OBD (${t['host']}:${t['port']})';
          _wifiSub = _wifiSocket!.listen(
            (Uint8List data) => _handleIncoming(data),
            onDone: () => disconnect(),
            onError: (_) => disconnect(),
          );
          await _initElm327();
          return true;
        } catch (_) {
          await _wifiSocket?.close();
          _wifiSocket = null;
        }
      }
    } catch (_) {}

    await disconnect();
    return false;
  }

  void _handleIncoming(Uint8List data) {
    final chunk = ascii.decode(data, allowInvalid: true);
    _rxBuffer.write(chunk);
    if (chunk.contains('>')) {
      final res = _rxBuffer.toString().replaceAll('>', '').trim();
      _rxBuffer.clear();
      if (_responseCompleter != null && !_responseCompleter!.isCompleted) {
        _responseCompleter!.complete(res);
      }
      _responseCompleter = null;
    }
  }

  Future<void> _initElm327() async {
    await sendCommand('ATZ', timeoutMs: 2500);
    await sendCommand('ATE0');
    await sendCommand('ATL0');
    await sendCommand('ATS0');
    await sendCommand('ATH0');
    await sendCommand('ATSP0');
  }

  void enableDemoMode() {
    demoMode = true;
    connectedDeviceName = 'محاكي فكرت (Demo Mode)';
  }

  Future<void> disconnect() async {
    demoMode = false;
    isBleMode = false;
    isWifiMode = false;

    await _wifiSub?.cancel();
    _wifiSub = null;
    await _wifiSocket?.close();
    _wifiSocket = null;

    await _bleSub?.cancel();
    _bleSub = null;
    await _bleDevice?.disconnect();
    _bleDevice = null;
    _bleWriteChar = null;
    _bleNotifyChar = null;

    await _classicConn?.close();
    _classicConn = null;

    connectedDeviceName = '';
  }

  Future<String> sendCommand(String cmd, {int timeoutMs = 2000}) async {
    if (demoMode) return 'DEMO_OK';
    if (!isConnected) return 'NOT_CONNECTED';

    _rxBuffer.clear();
    _responseCompleter = Completer<String>();
    final bytes = utf8.encode('$cmd\r');

    if (isWifiMode && _wifiSocket != null) {
      _wifiSocket!.add(bytes);
      await _wifiSocket!.flush();
    } else if (isBleMode && _bleWriteChar != null) {
      await _bleWriteChar!.write(
        bytes,
        withoutResponse: _bleWriteChar!.properties.writeWithoutResponse,
      );
    } else if (_classicConn != null) {
      _classicConn!.output.add(Uint8List.fromList(bytes));
      await _classicConn!.output.allSent;
    }

    try {
      return await _responseCompleter!.future
          .timeout(Duration(milliseconds: timeoutMs));
    } catch (_) {
      return 'TIMEOUT';
    }
  }

  Future<List<DtcCode>> readEngineDtcs() async {
    await loadDatabase();
    if (demoMode) {
      return [
        DtcCode.fromMap('P0171', _codesDb['P0171']),
        DtcCode.fromMap('P0300', _codesDb['P0300']),
      ];
    }
    await sendCommand('ATSH7E0');
    final raw = await sendCommand('03', timeoutMs: 3000);
    return _parseDtcs(raw);
  }

  String analyzeRootCause(List<DtcCode> codes) {
    final set = codes.map((e) => e.code).toSet();
    if (set.contains('P0171') && set.contains('P0300')) {
      return 'تحليل ذكي: العطلين P0171 و P0300 سببهما واحد غالباً — تسريب هواء (فاكيوم) أو ضعف طرمبة البنزين.';
    }
    if (set.contains('P0133') && set.contains('P0420')) {
      return 'تحليل ذكي: ضعف حساس الأوكسجين الأمامي قد يسبب قراءة كاذبة لتلف دبة التلوث.';
    }
    if (codes.isEmpty) return 'السيارة سليمة ولا توجد أعطال مسجلة.';
    return 'ابدأ بفحص الكود الأعلى خطورة أولاً.';
  }

  Future<bool> clearDtcs() async {
    if (demoMode) return true;
    final res = await sendCommand('04', timeoutMs: 3000);
    return res.contains('44') || res.contains('OK');
  }

  Future<List<DtcCode>> readModuleDtcs(String header, String cmd) async {
    if (demoMode) return [];
    await sendCommand('ATSH$header');
    final raw = await sendCommand(cmd, timeoutMs: 3500);
    await sendCommand('ATSH7E0');
    return _parseDtcs(raw);
  }

  Future<AntiScamResult> runAntiScamCheck() async {
    if (demoMode) {
      return AntiScamResult(
        kmSinceClear: 12,
        minutesSinceClear: 18,
        suspicious: true,
        message: 'تحذير! تم مسح الأعطال حديثاً قبل 12 كم فقط!',
      );
    }
    int km = 0, mins = 0;
    final cKm = (await sendCommand('0131')).replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (cKm.contains('4131')) {
      final i = cKm.indexOf('4131') + 4;
      if (cKm.length >= i + 4) {
        km = (int.parse(cKm.substring(i, i + 2), radix: 16) * 256) +
            int.parse(cKm.substring(i + 2, i + 4), radix: 16);
      }
    }
    final cMin = (await sendCommand('014E')).replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (cMin.contains('414E')) {
      final i = cMin.indexOf('414E') + 4;
      if (cMin.length >= i + 4) {
        mins = (int.parse(cMin.substring(i, i + 2), radix: 16) * 256) +
            int.parse(cMin.substring(i + 2, i + 4), radix: 16);
      }
    }
    final suspicious = km < 100 || mins < 60;
    return AntiScamResult(
      kmSinceClear: km,
      minutesSinceClear: mins,
      suspicious: suspicious,
      message: suspicious
          ? 'تحذير! تم مسح الأعطال حديثاً قبل $km كم (منذ $mins دقيقة).'
          : 'مطمئن: آخر مسح للأعطال كان قبل $km كم ($mins دقيقة).',
    );
  }

  Future<int> readRpm() async {
    if (demoMode) return 850 + _rng.nextInt(1900);
    final clean = (await sendCommand('010C')).replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (clean.length >= 8 && clean.contains('410C')) {
      final idx = clean.indexOf('410C') + 4;
      if (clean.length >= idx + 4) {
        return ((int.parse(clean.substring(idx, idx + 2), radix: 16) * 256) +
                int.parse(clean.substring(idx + 2, idx + 4), radix: 16)) ~/ 4;
      }
    }
    return 0;
  }

  Future<int> readSpeed() async {
    if (demoMode) return 45 + _rng.nextInt(60);
    final clean = (await sendCommand('010D')).replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (clean.contains('410D')) {
      final idx = clean.indexOf('410D') + 4;
      if (clean.length >= idx + 2) return int.parse(clean.substring(idx, idx + 2), radix: 16);
    }
    return 0;
  }

  Future<int> readCoolantTemp() async {
    if (demoMode) return 88 + _rng.nextInt(12);
    final clean = (await sendCommand('0105')).replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (clean.contains('4105')) {
      final idx = clean.indexOf('4105') + 4;
      if (clean.length >= idx + 2) return int.parse(clean.substring(idx, idx + 2), radix: 16) - 40;
    }
    return 0;
  }

  Future<String> readVoltage() async {
    if (demoMode) return '14.${_rng.nextInt(4)}V';
    final res = await sendCommand('ATRV');
    return res.contains('V') ? res : '0.0V';
  }

  Future<String> readVin() async {
    if (demoMode) return '1HGCM82633A004352 (بيانات محاكاة)';
    return await sendCommand('0902', timeoutMs: 3000);
  }

  /// ميزة 8: قراءة فولتية حساس الأوكسجين (0114 أمامي، 0115 خلفي)
  Future<double> readO2Voltage(String pid) async {
    if (demoMode) {
      return pid == "0114"
          ? 0.1 + (_rng.nextDouble() * 0.8)
          : 0.42 + (_rng.nextDouble() * 0.08);
    }
    final clean = (await sendCommand(pid)).replaceAll(RegExp(r"[^0-9A-Fa-f]"), "");
    final header = "41${pid.substring(2)}";
    if (clean.contains(header)) {
      final idx = clean.indexOf(header) + 4;
      if (clean.length >= idx + 2) {
        return int.parse(clean.substring(idx, idx + 2), radix: 16) / 200.0;
      }
    }
    return 0.0;
  }

  /// ميزة 9: قراءة تدفق الهواء MAF (جرام/ثانية) لحساب صرفية البنزين
  Future<double> readMaf() async {
    if (demoMode) return 3.5 + (_rng.nextDouble() * 14.0);
    final clean = (await sendCommand("0110")).replaceAll(RegExp(r"[^0-9A-Fa-f]"), "");
    if (clean.contains("4110")) {
      final idx = clean.indexOf("4110") + 4;
      if (clean.length >= idx + 4) {
        final a = int.parse(clean.substring(idx, idx + 2), radix: 16);
        final b = int.parse(clean.substring(idx + 2, idx + 4), radix: 16);
        return ((a * 256) + b) / 100.0;
      }
    }
    return 0.0;
  }

  /// ميزة 7: كاشف التقطيع لكل سلندر (Mode $06)
  Future<double> readFuelTrim(String pid) async {
    if (demoMode) {
      return pid == "0106" ? 1.5 : -0.8;
    }
    final raw = await sendCommand(pid, timeoutMs: 2000);
    final clean = raw.replaceAll(RegExp(r"[^0-9A-Fa-f]"), "");
    final header = "41${pid.substring(2)}";
    if (clean.contains(header)) {
      final idx = clean.indexOf(header) + 4;
      if (clean.length >= idx + 2) {
        final a = int.parse(clean.substring(idx, idx + 2), radix: 16);
        return (a - 128) * 100.0 / 128.0;
      }
    }
    return 0.0;
  }

  Future> readAirFuelMetrics() async {
    final maf = await readMaf();
    final stft = await readFuelTrim("0106");
    final ltft = await readFuelTrim("0107");
    final totalTrim = stft + ltft;
    // تقريب AFR النظري استناداً إلى إجمالي تصحيح الوقود (14.7 هو المثالي للبنزين)
    final afr = 14.7 * (1.0 + (totalTrim / 100.0));
    return {
      "maf": maf,
      "stft": stft,
      "ltft": ltft,
      "totalTrim": totalTrim,
      "afr": afr,
    };
  }

  Future<double> readFuelTrim(String pid) async {
    if (demoMode) {
      return pid == "0106" ? 1.5 : -0.8;
    }
    final raw = await sendCommand(pid, timeoutMs: 2000);
    final clean = raw.replaceAll(RegExp(r"[^0-9A-Fa-f]"), "");
    final header = "41${pid.substring(2)}";
    if (clean.contains(header)) {
      final idx = clean.indexOf(header) + 4;
      if (clean.length >= idx + 2) {
        final a = int.parse(clean.substring(idx, idx + 2), radix: 16);
        return (a - 128) * 100.0 / 128.0;
      }
    }
    return 0.0;
  }

  Future> readAirFuelMetrics() async {
    final maf = await readMaf();
    final stft = await readFuelTrim("0106");
    final ltft = await readFuelTrim("0107");
    final totalTrim = stft + ltft;
    // تقريب AFR النظري استناداً إلى إجمالي تصحيح الوقود (14.7 هو المثالي للبنزين)
    final afr = 14.7 * (1.0 + (totalTrim / 100.0));
    return {
      "maf": maf,
      "stft": stft,
      "ltft": ltft,
      "totalTrim": totalTrim,
      "afr": afr,
    };
  }

  Future> readMisfireCounters() async {
    if (demoMode) {
      return {
        "سلندر 1": 0,
        "سلندر 2": 14,
        "سلندر 3": 2,
        "سلندر 4": 0,
      };
    }
    final Map<String, int> counts = {};
    // MID 0xA2 إلى 0xA5 (السلندرات 1..4 في أغلب سيارات OBD-II القياسية)
    const mids = ["A2", "A3", "A4", "A5", "A6", "A7"];
    for (int i = 0; i < mids.length; i++) {
      final raw = await sendCommand("06${mids[i]}", timeoutMs: 2500);
      final clean = raw.replaceAll(RegExp(r"[^0-9A-Fa-f]"), "");
      if (clean.contains("46${mids[i]}")) {
        final idx = clean.indexOf("46${mids[i]}") + 4;
        if (clean.length >= idx + 6) {
          final val = int.parse(clean.substring(idx + 2, idx + 6), radix: 16);
          counts["سلندر ${i + 1}"] = val;
        }
      }
    }
    return counts;
  }

  List<DtcCode> _parseDtcs(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (clean.isEmpty ||
        raw.contains('NO DATA') ||
        raw.contains('ERROR') ||
        raw.contains('TIMEOUT')) return [];

    final List<DtcCode> results = [];
    String data = clean.startsWith('43') ? clean.substring(2) : clean;
    for (int i = 0; i + 4 <= data.length; i += 4) {
      final chunk = data.substring(i, i + 4);
      if (chunk == '0000') continue;
      final firstNibble = int.parse(chunk[0], radix: 16);
      const prefixes = ['P', 'C', 'B', 'U'];
      final code = '${prefixes[(firstNibble >> 2) & 0x03]}${firstNibble & 0x03}${chunk.substring(1)}'.toUpperCase();
      results.add(DtcCode.fromMap(code, _codesDb[code]));
    }
    return results;
  }
}
