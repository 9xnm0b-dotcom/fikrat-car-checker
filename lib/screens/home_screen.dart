import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart' as classic;
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as ble;
import 'package:permission_handler/permission_handler.dart';
import '../models/dtc_code.dart';
import '../services/obd_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ObdService _obd = ObdService();
  List<DtcCode> _codes = [];
  bool _loading = false;
  bool _simpleMode = true;
  String _status = 'غير متصل بالقطعة';

  bool _isObdName(String name) {
    final n = name.toUpperCase();
    return n.contains('OBD') ||
        n.contains('ELM') ||
        n.contains('VGATE') ||
        n.contains('ICAR') ||
        n.contains('KONNWEI') ||
        n.contains('V-LINK') ||
        n.contains('CARISTA');
  }

  /// اتصال ذكي وتلقائي: يكتشف النوع (Classic أو BLE) ويتصل مباشرة
  Future<void> _autoConnect() async {
    await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.location,
    ].request();

    setState(() {
      _loading = true;
      _status = 'جاري البحث التلقائي عن قطعة OBD...';
    });

    // 1. المحاولة الأولى: فحص أجهزة Bluetooth Classic المقترنة
    try {
      final classicDevices = await _obd.getPairedDevices();
      final matchedClassic = classicDevices
          .where((d) => _isObdName(d.name ?? ''))
          .toList();

      for (final d in matchedClassic) {
        setState(() => _status = 'تم اكتشاف ${d.name ?? "Classic"}، جاري الاتصال...');
        final ok = await _obd.connect(d);
        if (ok && mounted) {
          setState(() {
            _loading = false;
            _status = 'متصل تلقائياً: ${_obd.connectedDeviceName}';
          });
          return;
        }
      }
    } catch (_) {}

    // 2. المحاولة الثانية: فحص أجهزة BLE (4.0 / 5.0) القريبة
    try {
      if (mounted) {
        setState(() => _status = 'جاري البحث عن قطع BLE (4.0 / 5.0)...');
      }
      final bleResults = await _obd.scanBleDevices(seconds: 5);
      final matchedBle = bleResults.where((r) {
        final name = r.device.platformName;
        return _isObdName(name);
      }).toList();

      for (final r in matchedBle) {
        final name = r.device.platformName.isNotEmpty
            ? r.device.platformName
            : r.device.remoteId.str;
        if (mounted) {
          setState(() => _status = 'تم اكتشاف $name، جاري الاتصال...');
        }
        final ok = await _obd.connectBle(r.device);
        if (ok && mounted) {
          setState(() {
            _loading = false;
            _status = 'متصل تلقائياً: ${_obd.connectedDeviceName}';
          });
          return;
        }
      }
    } catch (_) {}

    // 3. المحاولة الثالثة: فحص قطع Wi-Fi OBD (192.168.0.10:35000 / 192.168.1.10:35000)
    try {
      if (mounted) {
        setState(() => _status = 'جاري البحث عن قطعة Wi-Fi OBD...');
      }
      final ok = await _obd.connectWifi();
      if (ok && mounted) {
        setState(() {
          _loading = false;
          _status = 'متصل تلقائياً: \${_obd.connectedDeviceName}';
        });
        return;
      }
    } catch (_) {}

    // 3. في حال لم يتم العثور تلقائياً: افتح نافذة سريعة لوضع المحاكاة أو إعادة المحاولة
    if (!mounted) return;
    setState(() {
      _loading = false;
      _status = 'لم يتم العثور على قطعة OBD تلقائياً';
    });

    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'لم يتم العثور على قطعة OBD',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('تأكد أن القطعة موصولة بالسيارة والبلوتوث مفعّل في هاتفك.'),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _autoConnect();
              },
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة البحث التلقائي'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _obd.enableDemoMode();
                setState(() => _status = _obd.connectedDeviceName);
              },
              icon: const Icon(Icons.play_circle, color: Colors.amberAccent),
              label: const Text('تشغيل وضع المحاكاة (بدون سيارة)'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _scanEngine() async {
    if (!_obd.isConnected) {
      await _autoConnect();
      if (!_obd.isConnected) return;
    }
    setState(() {
      _loading = true;
      _status = 'جاري فحص عقل المحرك...';
    });
    final res = await _obd.readEngineDtcs();
    setState(() {
      _codes = res;
      _loading = false;
      _status = res.isEmpty
          ? 'السيارة سليمة (لا توجد أعطال)'
          : 'تم العثور على ${res.length} عطل';
    });
  }

  Future<void> _clearEngine() async {
    if (!_obd.isConnected) return;
    setState(() => _loading = true);
    final ok = await _obd.clearDtcs();
    setState(() {
      _loading = false;
      if (ok) _codes.clear();
      _status = ok ? 'تم مسح الأعطال بنجاح' : 'تعذر المسح';
    });
  }

  Color _severityColor(String sev) {
    if (sev.contains("عالية")) return Colors.redAccent;
    if (sev.contains("متوسطة")) return Colors.amberAccent;
    return Colors.greenAccent;
  }

  String _driveAdvice(String sev) {
    if (sev.contains("عالية")) return "أوقف السيارة أو افحصها فوراً";
    if (sev.contains("متوسطة")) return "قُد بحذر وراجع الورشة قريباً";
    return "يمكنك متابعة القيادة طبيعياً";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fikrat AutoDiag'),
        actions: [
          Row(
            children: [
              Text(_simpleMode ? 'مبسط' : 'محترف'),
              Switch(
                value: _simpleMode,
                onChanged: (v) => setState(() => _simpleMode = v),
              ),
            ],
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Card(
              child: ListTile(
                leading: Icon(
                  _obd.isConnected
                      ? Icons.bluetooth_connected
                      : Icons.bluetooth_disabled,
                  color: _obd.isConnected
                      ? Colors.greenAccent
                      : Colors.redAccent,
                ),
                title: Text(_status),
                trailing: ElevatedButton(
                  onPressed: _loading
                      ? null
                      : _obd.isConnected
                          ? () async {
                              await _obd.disconnect();
                              setState(() => _status = 'تم قطع الاتصال');
                            }
                          : _autoConnect,
                  child: Text(_obd.isConnected ? 'فصل' : 'اتصال تلقائي'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _loading ? null : _scanEngine,
                    icon: const Icon(Icons.search),
                    label: const Text('فحص الأعطال'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(14),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loading ? null : _clearEngine,
                    icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
                    label: const Text('مسح الأعطال'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(14),
                    ),
                  ),
                ),
              ],
            ),
            if (_codes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Card(
                color: const Color(0xFF0C4A6E),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(_obd.analyzeRootCause(_codes)),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_loading) const LinearProgressIndicator(),
            Expanded(
              child: _codes.isEmpty
                  ? const Center(child: Text('اضغط "فحص الأعطال" للبدء'))
                  : ListView.builder(
                      itemCount: _codes.length,
                      itemBuilder: (ctx, i) {
                        final c = _codes[i];
                        final col = _severityColor(c.severity);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          shape: RoundedRectangleBorder(
                            side: BorderSide(color: col, width: 1.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            leading: Icon(Icons.circle, color: col),
                            title: Text(
                              '${c.code} — ${c.title}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                _simpleMode
                                    ? 'الحكم: ${_driveAdvice(c.severity)}\nالخلاصة: ${c.simple}'
                                    : 'الخطورة: ${c.severity}\nالأسباب المحتملة: ${c.causes}',
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
