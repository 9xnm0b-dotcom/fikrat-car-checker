import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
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

  Future<void> _connectDialog() async {
    await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.location,
    ].request();

    final devices = await _obd.getPairedDevices();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          const Text('اختر قطعة الفحص (ELM327)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const Divider(),
          if (devices.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text('لا توجد أجهزة بلوتوث مقترنة.')),
          ...devices.map((BluetoothDevice d) => ListTile(
                leading: const Icon(Icons.bluetooth),
                title: Text(d.name ?? 'جهاز غير معروف'),
                subtitle: Text(d.address),
                onTap: () async {
                  Navigator.pop(ctx);
                  setState(() {
                    _loading = true;
                    _status = 'جاري الاتصال...';
                  });
                  final ok = await _obd.connect(d);
                  setState(() {
                    _loading = false;
                    _status = ok ? 'متصل: ${_obd.connectedDeviceName}' : 'فشل الاتصال';
                  });
                },
              )),
        ],
      ),
    );
  }

  Future<void> _scanEngine() async {
    if (!_obd.isConnected) {
      _connectDialog();
      return;
    }
    setState(() {
      _loading = true;
      _status = 'جاري فحص عقل المحرك...';
    });
    final res = await _obd.readEngineDtcs();
    setState(() {
      _codes = res;
      _loading = false;
      _status = res.isEmpty ? 'السيارة سليمة (لا توجد أعطال)' : 'تم العثور على ${res.length} عطل';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('فكرت كار جيكر'),
        actions: [
          Row(
            children: [
              Text(_simpleMode ? 'مبسط' : 'محترف'),
              Switch(value: _simpleMode, onChanged: (v) => setState(() => _simpleMode = v)),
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
                  _obd.isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                  color: _obd.isConnected ? Colors.greenAccent : Colors.redAccent,
                ),
                title: Text(_status),
                trailing: ElevatedButton(
                  onPressed: _obd.isConnected
                      ? () async {
                          await _obd.disconnect();
                          setState(() => _status = 'تم قطع الاتصال');
                        }
                      : _connectDialog,
                  child: Text(_obd.isConnected ? 'فصل' : 'اتصال'),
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
                    style: ElevatedButton.styleFrom(padding: const EdgeInsets.all(14)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loading ? null : _clearEngine,
                    icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
                    label: const Text('مسح الأعطال'),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(14)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading) const LinearProgressIndicator(),
            Expanded(
              child: _codes.isEmpty
                  ? const Center(child: Text('اضغط "فحص الأعطال" للبدء'))
                  : ListView.builder(
                      itemCount: _codes.length,
                      itemBuilder: (ctx, i) {
                        final c = _codes[i];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            title: Text('${c.code} — ${c.title}', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(_simpleMode
                                  ? 'الخلاصة: ${c.simple}\nالخطورة: ${c.severity}'
                                  : 'الخطورة: ${c.severity}\nالأسباب المحتملة: ${c.causes}'),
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
