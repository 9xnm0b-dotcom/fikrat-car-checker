import 'dart:async';
import 'package:flutter/material.dart';
import '../services/obd_service.dart';

class LiveDashboardScreen extends StatefulWidget {
  const LiveDashboardScreen({super.key});

  @override
  State<LiveDashboardScreen> createState() => _LiveDashboardScreenState();
}

class _LiveDashboardScreenState extends State<LiveDashboardScreen> {
  final ObdService _obd = ObdService();
  Timer? _timer;
  bool _running = false;
  bool _hudMode = false;
  int _rpm = 0, _speed = 0, _temp = 0;
  String _volt = '0.0V';

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    if (!_obd.isConnected) return;
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(milliseconds: 900), (_) async {
      final r = await _obd.readRpm();
      final s = await _obd.readSpeed();
      final t = await _obd.readCoolantTemp();
      final v = await _obd.readVoltage();
      if (mounted) {
        setState(() {
          _rpm = r;
          _speed = s;
          _temp = t;
          _volt = v;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _gauge(String label, String value, Color color) {
    return Card(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(value, style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 15)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final grid = GridView.count(
      crossAxisCount: 2,
      padding: const EdgeInsets.all(16),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      children: [
        _gauge('دورات المحرك (RPM)', '$_rpm', Colors.cyanAccent),
        _gauge('السرعة (km/h)', '$_speed', Colors.greenAccent),
        _gauge('حرارة المحرك (°C)', '$_temp', _temp > 102 ? Colors.redAccent : Colors.orangeAccent),
        _gauge('فولتية البطارية', _volt, Colors.amberAccent),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('العدادات الحية'),
        actions: [
          IconButton(
            icon: Icon(_hudMode ? Icons.flip_to_front : Icons.flip),
            tooltip: 'وضع الانعكاس HUD',
            onPressed: () => setState(() => _hudMode = !_hudMode),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _hudMode
                ? Transform(alignment: Alignment.center, transform: Matrix4.rotationY(3.14159), child: grid)
                : grid,
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _toggle,
                icon: Icon(_running ? Icons.stop : Icons.play_arrow),
                label: Text(_running ? 'إيقاف القراءة الحية' : 'بدء القراءة الحية'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
