import 'dart:async';
import 'package:flutter/material.dart';
import '../services/obd_service.dart';
import '../widgets/gauge_widget.dart';

class AirFuelPage extends StatefulWidget {
  const AirFuelPage({super.key});

  @override
  State<AirFuelPage> createState() => _AirFuelPageState();
}

class _AirFuelPageState extends State<AirFuelPage> {
  final ObdService _obd = ObdService();
  Timer? _timer;
  bool _running = false;

  double _maf = 0;
  double _stft = 0;
  double _ltft = 0;
  double _totalTrim = 0;
  double _afr = 14.7;
  double _timing = 0.0;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    if (!_obd.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اتصل بوصلة الفحص OBD-II أولاً')),
      );
      return;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(milliseconds: 400), (_) async {
      final m = await _obd.readAirFuelMetrics();
      if (!mounted) return;
      setState(() {
        _maf = m['maf'] ?? 0;
        _stft = m['stft'] ?? 0;
        _ltft = m['ltft'] ?? 0;
        _totalTrim = m['totalTrim'] ?? 0;
        _afr = m['afr'] ?? 14.7;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isLean = _totalTrim > 5.0;
    final bool isRich = _totalTrim < -5.0;
    final Color statusColor = isLean
        ? Colors.redAccent
        : (isRich ? Colors.amberAccent : Colors.greenAccent);
    final String statusTitle = isLean
        ? 'خليط فقير (Lean) — هواء أكثر من البنزين'
        : (isRich
            ? 'خليط غني (Rich) — بنزين أكثر من الهواء'
            : 'خليط مثالي (Stoichiometric ~ 14.7:1)');
    final String statusDesc = isLean
        ? 'الكمبيوتر يزيد ضخ البخاخات لتعويض نقص الوقود أو تسريب هواء (فاكيوم).'
        : (isRich
            ? 'الكمبيوتر يقلل ضخ البخاخات بسبب زيادة الوقود أو ضعف فلتر الهواء/البخاخ.'
            : 'الاحتراق متوازن جداً ونسبة الهواء إلى الوقود ضمن المعدل الطبيعي.');

    return Scaffold(
      appBar: AppBar(title: const Text('الهواء والوقود والخليط (AFR)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // بطاقة حالة الخليط الحية
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.15),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: statusColor.withOpacity(0.6)),
            ),
            child: Column(
              children: [
                Text(
                  statusTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  statusDesc,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // جيج الخليط AFR + جيج الهواء MAF
          Row(
            children: [
              Expanded(
                child: RadialGauge(
                  title: 'نسبة الخليط (AFR)',
                  value: _afr,
                  min: 10,
                  max: 20,
                  unit: 'AFR',
                  activeColor: statusColor,
                  dangerStart: 16.0,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: RadialGauge(
                  title: 'مقدار الهواء (MAF)',
                  value: _maf,
                  min: 0,
                  max: 150,
                  unit: 'g/s',
                  activeColor: Colors.cyanAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // جيجات البخاخات STFT & LTFT
          Row(
            children: [
              Expanded(
                child: RadialGauge(
                  title: 'تصحيح البخ القصير',
                  value: _stft,
                  min: -25,
                  max: 25,
                  unit: '%',
                  activeColor: Colors.lightBlueAccent,
                  dangerStart: 10,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: RadialGauge(
                  title: 'تصحيح البخ الطويل',
                  value: _ltft,
                  min: -25,
                  max: 25,
                  unit: '%',
                  activeColor: Colors.purpleAccent,
                  dangerStart: 10,
                ),
              ),
                      ),

          const SizedBox(height: 12),
          Center(
            child: RadialGauge(
              title: "توقيت الشرارة (Timing)",
              value: _timing,
              min: -10,
              max: 50,
              unit: "°BTDC",
              activeColor: Colors.amberAccent,
              dangerStart: 42,
              size: 155,
            ),
          ),
        ],
          ),
          const SizedBox(height: 18),

          ElevatedButton.icon(
            onPressed: _toggle,
            icon: Icon(_running ? Icons.pause : Icons.play_arrow),
            label: Text(_running ? 'إيقاف القراءة اللحظية' : 'بدء القراءة اللحظية'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: const Color(0xFF0284C7),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }
}
