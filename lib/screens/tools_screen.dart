import 'batch3_pages.dart';
import '../models/dtc_code.dart';
import 'o2_fuel_pages.dart';
import '../services/report_service.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/obd_service.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key});

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  final ObdService _obd = ObdService();
  String _output = 'اختر أي أداة من القائمة بالأسفل للبدء';

  Future<void> _antiScam() async {
    if (!_obd.isConnected) {
      setState(() => _output = 'يرجى الاتصال بالقطعة أو تفعيل وضع المحاكاة أولاً.');
      return;
    }
    final res = await _obd.runAntiScamCheck();
    setState(() => _output = '🔍 نتيجة كاشف الغش:\n${res.message}');
  }

  Future<void> _readVin() async {
    if (!_obd.isConnected) {
      setState(() => _output = 'يرجى الاتصال بالقطعة أولاً.');
      return;
    }
    final vin = await _obd.readVin();
    setState(() => _output = 'رقم الشاصي (VIN):\n$vin');
  }

  // ميزة 6: اختبار البطارية والداينمو التفاعلي (3 خطوات)
  void _openBatteryWizard() {
    if (!_obd.isConnected) {
      setState(() => _output = 'يرجى الاتصال بالقطعة أولاً.');
      return;
    }
    int step = 0;
    String vOff = '-', vRun = '-';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('فحص البطارية والداينمو'),
          content: Text(
            step == 0
                ? 'الخطوة 1: اجعل المحرك مطفأً والسويتش على (ON)، ثم اضغط قياس.'
                : step == 1
                    ? 'الفولتية مطفأة: $vOff\n\nالخطوة 2: شغّل السيارة والمكيف، ثم اضغط قياس الشحن.'
                    : 'النتيجة النهائية:\n• البطارية مطفأة: $vOff\n• شحن الداينمو: $vRun\n(الطبيعي: 12.4V+ مطفأة / 13.8V–14.4V شحن)',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
            if (step < 2)
              ElevatedButton(
                onPressed: () async {
                  final v = await _obd.readVoltage();
                  setS(() {
                    if (step == 0) {
                      vOff = v;
                      step = 1;
                    } else {
                      vRun = v;
                      step = 2;
                    }
                  });
                },
                child: const Text('قياس الآن'),
              ),
          ],
        ),
      ),
    );
  }

  // ميزة 10: قياس تسارع 0-100 كم/س
  void _openAccelTest() {
    if (!_obd.isConnected) {
      setState(() => _output = 'يرجى الاتصال بالقطعة أولاً.');
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => const _AccelPage()));
  }

  // ميزة 17: دليل موقع فيشة الفحص OBD
  void _openPortLocator() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('دليل موقع فيشة الفحص (OBD-II)'),
        content: const SingleChildScrollView(
          child: Text(
            '• تويوتا / لكزس: أسفل الدركسون جهة اليسار قرب مقبض فتح الغطاء.\n\n'
            '• هيونداي / كيا: تحت الدركسون يساراً خلف غطاء بلاستيكي صغير أحياناً.\n\n'
            '• فورد / شيفروليه: أسفل الدركسون مباشرة فوق دعاسة الفرامل.\n\n'
            '• نيسان: أسفل لوحة الفيوزات اليسرى تحت الدركسون.\n\n'
            '• مرسيدس / BMW: جهة اليسار قرب راحة القدم أو أسفل حافة الدشبول.',
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ),
    );
  }

  // ميزة 18: حاسبة ومذكر الصيانة الدورية
  void _openMaintenance() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const _MaintenancePage()));
  }

  // ميزة 19: طرفية الأوامر للمحترفين (UDS Terminal)
  void _openTerminal() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const _TerminalPage()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('أدوات الصيانة والاختبار')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: const Color(0xFF0C4A6E),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_output, style: const TextStyle(fontSize: 15)),
            ),
          ),
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.verified_user, color: Colors.greenAccent),
            title: const Text('كاشف الغش (سيارات مستعملة)'),
            subtitle: const Text('معرفة متى آخر مرة تم مسح الأعطال'),
            trailing: ElevatedButton(onPressed: _antiScam, child: const Text('فحص')),
          ),
          ListTile(
            leading: const Icon(Icons.battery_charging_full, color: Colors.amberAccent),
            title: const Text('فحص البطارية والداينمو التفاعلي'),
            subtitle: const Text('اختبار موجه من 3 خطوات'),
            trailing: ElevatedButton(onPressed: _openBatteryWizard, child: const Text('بدء')),
          ),
          ListTile(
            leading: const Icon(Icons.timer, color: Colors.cyanAccent),
            title: const Text('قياس تسارع 0–100 كم/س'),
            subtitle: const Text('مؤقت دقيق مع حفظ الرقم القياسي'),
            trailing: ElevatedButton(onPressed: _openAccelTest, child: const Text('فتح')),
          ),
          ListTile(
            leading: const Icon(Icons.qr_code, color: Colors.white70),
            title: const Text('قراءة رقم الشاصي (VIN)'),
            trailing: ElevatedButton(onPressed: _readVin, child: const Text('قراءة')),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.auto_awesome, color: Colors.amberAccent),
            title: const Text('الميكانيكي الذكي (AI Mechanic)'),
            subtitle: const Text('تحليل الأعطال عبر Gemini API'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiMechanicPage())),
          ),
          ListTile(
            leading: const Icon(Icons.speed, color: Colors.redAccent),
            title: const Text('كاشف التقطيع لكل سلندر (Mode \$06)'),
            subtitle: const Text('معرفة البلك أو الكويل الضعيف'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MisfirePage())),
          ),
          ListTile(
            leading: const Icon(Icons.garage, color: Colors.lightBlueAccent),
            title: const Text('كراج السيارات (Multi-Car Garage)'),
            subtitle: const Text('حفظ ملفات السيارات ومقارنة الأعطال'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GaragePage())),
          ),
          ListTile(
            leading: const Icon(Icons.record_voice_over, color: Colors.greenAccent),
            title: const Text('مراقب الحرارة الصوتي الذكي'),
            subtitle: const Text('تنبيهات صوتية بالعربي أثناء القيادة'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VoiceAlertPage())),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.show_chart, color: Colors.greenAccent),
            title: const Text('فحص دبة التلوث وحساسات O2'),
            subtitle: const Text('رسم بياني حي للحساس الأمامي والخلفي'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const O2GraphPage())),
          ),
          ListTile(
            leading: const Icon(Icons.local_gas_station, color: Colors.amberAccent),
            title: const Text('استهلاك الوقود وتكلفة الرحلة'),
            subtitle: const Text('حساب لحظي بالدينار واللترات'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FuelTripPage())),
          ),
          ListTile(
            leading: const Icon(Icons.analytics, color: Colors.cyanAccent),
            title: const Text('الصندوق الأسود (تسجيل CSV)'),
            subtitle: const Text('تسجيل قراءات السيارة ومشاركتها'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DataLoggerPage())),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf, color: Colors.redAccent),
            title: const Text('تصدير تقرير فحص PDF عربي'),
            subtitle: const Text('تقرير جاهز للإرسال للواتساب والتيليغرام'),
            trailing: ElevatedButton(
              onPressed: () async {
                final vin = _obd.isConnected ? await _obd.readVin() : "غير متصل";
                final List<DtcCode> codes = _obd.isConnected ? await _obd.readEngineDtcs() : <DtcCode>[];
                await ReportService.exportPdfReport(
                  vin: vin,
                  codes: codes,
                  summary: _obd.analyzeRootCause(codes),
                );
              },
              child: const Text('تصدير'),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.location_on, color: Colors.orangeAccent),
            title: const Text('دليل موقع فيشة الفحص (OBD)'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: _openPortLocator,
          ),
          ListTile(
            leading: const Icon(Icons.event_note, color: Colors.lightBlueAccent),
            title: const Text('مذكر الصيانة الدورية (الدهن والفلاتر)'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: _openMaintenance,
          ),
          ListTile(
            leading: const Icon(Icons.terminal, color: Colors.purpleAccent),
            title: const Text('طرفية الأوامر (UDS / AT Terminal)'),
            subtitle: const Text('للمحترفين والفنيين'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: _openTerminal,
          ),
        ],
      ),
    );
  }
}

class _AccelPage extends StatefulWidget {
  const _AccelPage();
  @override
  State<_AccelPage> createState() => _AccelPageState();
}

class _AccelPageState extends State<_AccelPage> {
  final ObdService _obd = ObdService();
  final Stopwatch _sw = Stopwatch();
  Timer? _timer;
  int _speed = 0;
  double _best = 0;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _loadBest();
  }

  Future<void> _loadBest() async {
    final p = await SharedPreferences.getInstance();
    setState(() => _best = p.getDouble('best_0_100') ?? 0);
  }

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      _sw.stop();
      setState(() => _running = false);
      return;
    }
    _sw.reset();
    _sw.start();
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      final s = await _obd.readSpeed();
      if (!mounted) return;
      setState(() => _speed = s);
      if (s >= 100) {
        _timer?.cancel();
        _sw.stop();
        final sec = _sw.elapsedMilliseconds / 1000.0;
        final p = await SharedPreferences.getInstance();
        if (_best == 0 || sec < _best) {
          _best = sec;
          await p.setDouble('best_0_100', _best);
        }
        setState(() => _running = false);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sec = (_sw.elapsedMilliseconds / 1000.0).toStringAsFixed(2);
    return Scaffold(
      appBar: AppBar(title: const Text('تسارع 0–100 كم/س')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$sec ثانية', style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold, color: Colors.cyanAccent)),
            const SizedBox(height: 12),
            Text('السرعة الحالية: $_speed كم/س', style: const TextStyle(fontSize: 22)),
            const SizedBox(height: 12),
            Text(_best == 0 ? 'لا يوجد رقم قياسي بعد' : 'أسرع رقم قياسي: ${_best.toStringAsFixed(2)} ثانية',
                style: const TextStyle(color: Colors.amberAccent)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _toggle,
              icon: Icon(_running ? Icons.stop : Icons.play_arrow),
              label: Text(_running ? 'إيقاف' : 'ابدأ الاختبار'),
            ),
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('تنبيه: أجرِ الاختبار في مكان آمن فقط وتجنب الطرق العامة.',
                  textAlign: TextAlign.center, style: TextStyle(color: Colors.white54)),
            ),
          ],
        ),
      ),
    );
  }
}

class _MaintenancePage extends StatefulWidget {
  const _MaintenancePage();
  @override
  State<_MaintenancePage> createState() => _MaintenancePageState();
}

class _MaintenancePageState extends State<_MaintenancePage> {
  final _oilCtrl = TextEditingController();
  final _filterCtrl = TextEditingController();
  final _plugsCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _oilCtrl.text = p.getString('maint_oil') ?? '';
    _filterCtrl.text = p.getString('maint_filter') ?? '';
    _plugsCtrl.text = p.getString('maint_plugs') ?? '';
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('maint_oil', _oilCtrl.text);
    await p.setString('maint_filter', _filterCtrl.text);
    await p.setString('maint_plugs', _plugsCtrl.text);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ سجل الصيانة')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مذكر الصيانة الدورية')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(controller: _oilCtrl, decoration: const InputDecoration(labelText: 'تاريخ/عداد تبديل الدهن القادم', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _filterCtrl, decoration: const InputDecoration(labelText: 'موعد تبديل فلتر الهواء والبنزين', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(controller: _plugsCtrl, decoration: const InputDecoration(labelText: 'موعد تبديل البلكات ودهن الكير', border: OutlineInputBorder())),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, child: ElevatedButton(onPressed: _save, child: const Text('حفظ التذكيرات'))),
          ],
        ),
      ),
    );
  }
}

class _TerminalPage extends StatefulWidget {
  const _TerminalPage();
  @override
  State<_TerminalPage> createState() => _TerminalPageState();
}

class _TerminalPageState extends State<_TerminalPage> {
  final ObdService _obd = ObdService();
  final _cmdCtrl = TextEditingController(text: 'ATRV');
  final List<String> _log = [];

  Future<void> _send() async {
    final cmd = _cmdCtrl.text.trim();
    if (cmd.isEmpty) return;
    final res = await _obd.sendCommand(cmd);
    setState(() {
      _log.insert(0, '> $cmd\n$res');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('طرفية الأوامر (UDS / AT)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _cmdCtrl,
                    decoration: const InputDecoration(labelText: 'أدخل أمر AT أو Hex', border: OutlineInputBorder()),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _send, child: const Text('إرسال')),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: _log.length,
                itemBuilder: (_, i) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(_log[i], style: const TextStyle(fontFamily: 'monospace')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
