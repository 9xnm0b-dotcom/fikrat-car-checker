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
    _timer = Timer.periodic(const Duration(milliseconds: 180), (_) async {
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
    return Container(
      decoration: BoxDecoration(
        color: _hudMode ? Colors.black : const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(16),
        border: _hudMode ? Border.all(color: color.withOpacity(0.4)) : null,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: _hudMode ? 44 : 34,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                color: _hudMode ? color.withOpacity(0.85) : Colors.white70,
              ),
            ),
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
        _gauge('حرارة المحرك (°C)', '$_temp',
            _temp > 102 ? Colors.redAccent : Colors.orangeAccent),
        _gauge('فولتية البطارية', _volt, Colors.amberAccent),
      ],
    );

    return Scaffold(
      backgroundColor: _hudMode ? Colors.black : const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: _hudMode ? Colors.black : null,
        title: Text(_hudMode ? 'وضع HUD Pro (ليلي)' : 'العدادات الحية'),
        actions: [
          IconButton(
            icon: Icon(_hudMode ? Icons.flip_to_front : Icons.flip),
            tooltip: 'تبديل وضع HUD Pro',
            onPressed: () => setState(() => _hudMode = !_hudMode),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _hudMode
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.rotationY(3.14159),
                    child: grid,
                  )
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
