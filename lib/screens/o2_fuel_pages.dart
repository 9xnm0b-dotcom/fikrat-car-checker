import 'dart:async';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../services/obd_service.dart';
import '../services/report_service.dart';

/// ميزة 8: رسم بياني لحساسات الأوكسجين ودبة التلوث
class O2GraphPage extends StatefulWidget {
  const O2GraphPage({super.key});
  @override
  State<O2GraphPage> createState() => _O2GraphPageState();
}

class _O2GraphPageState extends State<O2GraphPage> {
  final ObdService _obd = ObdService();
  final List<FlSpot> _s1 = [];
  final List<FlSpot> _s2 = [];
  Timer? _timer;
  double _x = 0;
  bool _running = false;

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(milliseconds: 140), (_) async {
      final v1 = await _obd.readO2Voltage('0114');
      final v2 = await _obd.readO2Voltage('0115');
      if (!mounted) return;
      setState(() {
        _x += 0.5;
        _s1.add(FlSpot(_x, v1));
        _s2.add(FlSpot(_x, v2));
        if (_s1.length > 30) {
          _s1.removeAt(0);
          _s2.removeAt(0);
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فحص دبة التلوث (O2 Graph)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text(
              'الأزرق: الحساس الأمامي (يتذبذب طبيعياً)\nالأخضر: الحساس الخلفي (مستقر = دبة سليمة)',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Expanded(
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: 1.1,
                  lineBarsData: [
                    LineChartBarData(spots: _s1, color: Colors.cyanAccent, isCurved: true, dotData: const FlDotData(show: false)),
                    LineChartBarData(spots: _s2, color: Colors.greenAccent, isCurved: true, dotData: const FlDotData(show: false)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _toggle,
                icon: Icon(_running ? Icons.stop : Icons.play_arrow),
                label: Text(_running ? 'إيقاف الرسم' : 'بدء قراءة الحساسات'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ميزة 9: صرفية الوقود الحقيقية وتكلفة الرحلة
class FuelTripPage extends StatefulWidget {
  const FuelTripPage({super.key});
  @override
  State<FuelTripPage> createState() => _FuelTripPageState();
}

class _FuelTripPageState extends State<FuelTripPage> {
  final ObdService _obd = ObdService();
  final _priceCtrl = TextEditingController(text: '450'); // دينار للتر كمثال
  Timer? _timer;
  bool _running = false;
  double _lph = 0;
  double _totalLiters = 0;

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(milliseconds: 220), (_) async {
      final maf = await _obd.readMaf();
      // معادلة تقريبية للبنزين (AFR 14.7 وكثافة 745g/L)
      final litersPerSec = maf / (14.7 * 745.0);
      if (!mounted) return;
      setState(() {
        _lph = litersPerSec * 3600;
        _totalLiters += litersPerSec;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final price = double.tryParse(_priceCtrl.text) ?? 450;
    final cost = _totalLiters * price;
    return Scaffold(
      appBar: AppBar(title: const Text('صرفية الوقود وتكلفة الرحلة')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'سعر لتر البنزين (دينار)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            Text('${_lph.toStringAsFixed(2)} لتر/ساعة',
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: Colors.cyanAccent)),
            const SizedBox(height: 12),
            Text('الوقود المصروف: ${_totalLiters.toStringAsFixed(3)} لتر', style: const TextStyle(fontSize: 20)),
            const SizedBox(height: 8),
            Text('التكلفة الحالية: ${cost.toStringAsFixed(0)} دينار',
                style: const TextStyle(fontSize: 22, color: Colors.amberAccent, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _toggle,
              icon: Icon(_running ? Icons.stop : Icons.play_arrow),
              label: Text(_running ? 'إيقاف الحساب' : 'بدء حساب الرحلة'),
            ),
          ],
        ),
      ),
    );
  }
}

/// ميزة 13: مسجل الصندوق الأسود CSV
class DataLoggerPage extends StatefulWidget {
  const DataLoggerPage({super.key});
  @override
  State<DataLoggerPage> createState() => _DataLoggerPageState();
}

class _DataLoggerPageState extends State<DataLoggerPage> {
  final ObdService _obd = ObdService();
  final List<String> _rows = [];
  Timer? _timer;
  bool _recording = false;

  void _toggle() {
    if (_recording) {
      _timer?.cancel();
      setState(() => _recording = false);
      return;
    }
    setState(() => _recording = true);
    _timer = Timer.periodic(const Duration(milliseconds: 220), (_) async {
      final rpm = await _obd.readRpm();
      final spd = await _obd.readSpeed();
      final tmp = await _obd.readCoolantTemp();
      final v = await _obd.readVoltage();
      final ts = DateTime.now().toIso8601String().substring(11, 19);
      if (!mounted) return;
      setState(() => _rows.add('$ts,$rpm,$spd,$tmp,$v'));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الصندوق الأسود (CSV Logger)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text('عدد القراءات المسجلة: ${_rows.length}', style: const TextStyle(fontSize: 20)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _toggle,
                    icon: Icon(_recording ? Icons.stop : Icons.fiber_manual_record, color: Colors.redAccent),
                    label: Text(_recording ? 'إيقاف التسجيل' : 'بدء التسجيل'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _rows.isEmpty ? null : () => ReportService.saveAndShareCsv(_rows),
                    icon: const Icon(Icons.share),
                    label: const Text('تصدير CSV'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: _rows.length,
                itemBuilder: (_, i) => Text(_rows[_rows.length - 1 - i],
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
