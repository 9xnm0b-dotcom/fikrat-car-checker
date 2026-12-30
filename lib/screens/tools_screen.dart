import 'package:flutter/material.dart';
import '../services/obd_service.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key});

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  final ObdService _obd = ObdService();
  String _output = 'جاهز للاختبار';

  Future<void> _batteryTest() async {
    if (!_obd.isConnected) return;
    final v = await _obd.readVoltage();
    setState(() => _output = 'فولتية البطارية الحالية: $v\nالطبيعي والسيارة مطفأة: 12.4V إلى 12.7V\nالطبيعي والمحرك يعمل: 13.8V إلى 14.4V');
  }

  Future<void> _readVin() async {
    if (!_obd.isConnected) return;
    final vin = await _obd.readVin();
    setState(() => _output = 'رد رقم الشاصي (VIN):\n$vin');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('أدوات الصيانة والاختبار')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_output, style: const TextStyle(fontSize: 16)),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.battery_charging_full, color: Colors.amberAccent),
            title: const Text('فحص البطارية والداينمو'),
            trailing: ElevatedButton(onPressed: _batteryTest, child: const Text('فحص')),
          ),
          ListTile(
            leading: const Icon(Icons.qr_code, color: Colors.cyanAccent),
            title: const Text('قراءة رقم الشاصي (VIN)'),
            trailing: ElevatedButton(onPressed: _readVin, child: const Text('قراءة')),
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.picture_as_pdf),
            title: Text('تصدير تقرير PDF'),
            subtitle: Text('المرحلة التالية بعد نجاح أول APK'),
          ),
          const ListTile(
            leading: Icon(Icons.timer),
            title: Text('اختبار التسارع (0-100 كم/س)'),
            subtitle: Text('المرحلة التالية بعد نجاح أول APK'),
          ),
        ],
      ),
    );
  }
}
