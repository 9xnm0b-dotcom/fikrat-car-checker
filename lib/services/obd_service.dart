import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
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

  BluetoothConnection? _connection;
  bool demoMode = false; // ميزة 5: وضع المحاكاة بدون سيارة
  bool get isConnected =>
      demoMode || (_connection != null && _connection!.isConnected);
  String connectedDeviceName = '';

  final StringBuffer _rxBuffer = StringBuffer();
  Completer<String>? _responseCompleter;
  Map<String, dynamic> _codesDb = {};
  final Random _rng = Random();

  Future<void> loadDatabase() async {
    // 1. حاول تحميل النسخة المحدثة هوائياً أولاً
    final cached = await OtaService.getCachedCodes();
    if (cached != null && cached.isNotEmpty) {
      _codesDb = json.decode(cached);
      return;
    }
    // 2. إذا لا يوجد إنترنت مسبقاً، حمل النسخة المدمجة
    final raw = await rootBundle.loadString('assets/codes_ar.json');
    _codesDb = json.decode(raw);
  }

  Future<void> refreshDatabaseFromOta() async {
    final ok = await OtaService.syncDatabases();
    if (ok) {
      final cached = await OtaService.getCachedCodes();
      if (cached != null) {
        _codesDb = json.decode(cached);
      }
    }
  }

  Future<List<BluetoothDevice>> getPairedDevices() async {
    return await FlutterBluetoothSerial.instance.getBondedDevices();
  }

  Future<bool> connect(BluetoothDevice device) async {
    demoMode = false;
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
    } catch (_) {
      disconnect();
      return false;
    }
  }

  void enableDemoMode() {
    demoMode = true;
    connectedDeviceName = 'محاكي فكرت (Demo Mode)';
  }

  Future<void> disconnect() async {
    demoMode = false;
    await _connection?.close();
    _connection = null;
    connectedDeviceName = '';
  }

  Future<String> sendCommand(String cmd, {int timeoutMs = 2000}) async {
    if (demoMode) return 'DEMO_OK';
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

  /// ميزة 3: محلل السبب الجذري (Root Cause Analyzer)
  String analyzeRootCause(List<DtcCode> codes) {
    final set = codes.map((e) => e.code).toSet();
    if (set.contains('P0171') && set.contains('P0300')) {
      return 'تحليل ذكي: العطلين P0171 و P0300 سببهما واحد غالباً — تسريب هواء (فاكيوم) أو ضعف طرمبة البنزين. افحصهما قبل تبديل البلكات!';
    }
    if (set.contains('P0133') && set.contains('P0420')) {
      return 'تحليل ذكي: ضعف حساس الأوكسجين الأمامي قد يسبب قراءة كاذبة لتلف دبة التلوث. ابدأ بفحص الحساس أولاً.';
    }
    if (codes.isEmpty) {
      return 'السيارة سليمة ولا توجد أعطال مسجلة.';
    }
    return 'ابدأ بفحص الكود الأعلى خطورة أولاً، وبعد الإصلاح امسح الأعطال وأعد الفحص بعد قيادة 15 كم.';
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

  /// ميزة 1: كاشف الغش عند شراء سيارة مستعملة (Anti-Scam Check)
  Future<AntiScamResult> runAntiScamCheck() async {
    if (demoMode) {
      return AntiScamResult(
        kmSinceClear: 12,
        minutesSinceClear: 18,
        suspicious: true,
        message: 'تحذير! تم مسح الأعطال حديثاً قبل 12 كم فقط (منذ 18 دقيقة) — قد يكون لإخفاء عطل!',
      );
    }

    int km = 0;
    int mins = 0;

    final rKm = await sendCommand('0131');
    final cKm = rKm.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (cKm.contains('4131')) {
      final i = cKm.indexOf('4131') + 4;
      if (cKm.length >= i + 4) {
        final a = int.parse(cKm.substring(i, i + 2), radix: 16);
        final b = int.parse(cKm.substring(i + 2, i + 4), radix: 16);
        km = (a * 256) + b;
      }
    }

    final rMin = await sendCommand('014E');
    final cMin = rMin.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
    if (cMin.contains('414E')) {
      final i = cMin.indexOf('414E') + 4;
      if (cMin.length >= i + 4) {
        final a = int.parse(cMin.substring(i, i + 2), radix: 16);
        final b = int.parse(cMin.substring(i + 2, i + 4), radix: 16);
        mins = (a * 256) + b;
      }
    }

    final suspicious = km < 100 || mins < 60;
    final msg = suspicious
        ? 'تحذير! تم مسح الأعطال حديثاً قبل $km كم (منذ $mins دقيقة). افحص السيارة جيداً قبل الشراء.'
        : 'مطمئن: آخر مسح للأعطال كان قبل $km كم ($mins دقيقة).';

    return AntiScamResult(
      kmSinceClear: km,
      minutesSinceClear: mins,
      suspicious: suspicious,
      message: msg,
    );
  }

  Future<int> readRpm() async {
    if (demoMode) return 850 + _rng.nextInt(1900);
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
    if (demoMode) return 45 + _rng.nextInt(60);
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
    if (demoMode) return 88 + _rng.nextInt(12);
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
    if (demoMode) return '14.${_rng.nextInt(4)}V';
    final res = await sendCommand('ATRV');
    return res.contains('V') ? res : '0.0V';
  }

  Future<String> readVin() async {
    if (demoMode) return '1HGCM82633A004352 (بيانات محاكاة)';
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
