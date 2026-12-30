import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../services/obd_service.dart';

/// ميزة 4: التشخيص بالذكاء الاصطناعي (AI Mechanic عبر Gemini API)
class AiMechanicPage extends StatefulWidget {
  const AiMechanicPage({super.key});
  @override
  State<AiMechanicPage> createState() => _AiMechanicPageState();
}

class _AiMechanicPageState extends State<AiMechanicPage> {
  final ObdService _obd = ObdService();
  final _keyCtrl = TextEditingController();
  final _carCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _result = 'أدخل مفتاح Gemini API الخاص بك ونوع السيارة واضغط تحليل.';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadKey();
  }

  Future<void> _loadKey() async {
    final p = await SharedPreferences.getInstance();
    _keyCtrl.text = p.getString('gemini_api_key') ?? '';
  }

  Future<void> _analyze() async {
    final key = _keyCtrl.text.trim();
    if (key.isEmpty) {
      setState(() => _result = 'يرجى إدخال مفتاح Gemini API أولاً.');
      return;
    }
    final p = await SharedPreferences.getInstance();
    await p.setString('gemini_api_key', key);

    setState(() {
      _loading = true;
      _result = 'جاري جمع بيانات السيارة وإرسالها للذكاء الاصطناعي...';
    });

    try {
      String codesStr = 'غير متصل بالسيارة';
      String liveStr = '';
      if (_obd.isConnected) {
        final codes = await _obd.readEngineDtcs();
        codesStr = codes.isEmpty
            ? 'لا توجد أكواد عطل'
            : codes.map((c) => '${c.code} (${c.title})').join(', ');
        final rpm = await _obd.readRpm();
        final tmp = await _obd.readCoolantTemp();
        final volt = await _obd.readVoltage();
        liveStr = 'RPM: $rpm | الحرارة: $tmp°C | الفولت: $volt';
      }

      final prompt = '''
أنت خبير فحص سيارات عربي. أعطني تشخيصاً عملياً ومرتباً باللهجة العربية المبسطة:
- نوع السيارة: ${_carCtrl.text.trim().isEmpty ? "غير محدد" : _carCtrl.text.trim()}
- الأكواد: $codesStr
- القراءات الحية: $liveStr
- ملاحظات السائق: ${_notesCtrl.text.trim()}

أعطني: 1) السبب الأرجح، 2) خطوات الفحص من الأسهل للأصعب، 3) هل القيادة آمنة الآن؟
''';

      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=$key',
      );
      final resp = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ]
        }),
      );

      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        final text = data['candidates']?[0]?['content']?['parts']?[0]?['text'] ??
            'لم يصل رد واضح.';
        setState(() => _result = text);
      } else {
        setState(() => _result = 'خطأ من الخادم (${resp.statusCode}): تأكد من صحة المفتاح والإنترنت.');
      }
    } catch (e) {
      setState(() => _result = 'تعذر الاتصال: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الميكانيكي الذكي (AI Mechanic)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            TextField(
              controller: _keyCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'مفتاح Gemini API (يُحفظ في هاتفك فقط)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _carCtrl,
              decoration: const InputDecoration(
                labelText: 'نوع السيارة والموديل (مثال: كامري 2020)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              decoration: const InputDecoration(
                labelText: 'الأعراض التي تلاحظها (تقطيع، دخان، صوت...)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _loading ? null : _analyze,
              icon: const Icon(Icons.auto_awesome),
              label: Text(_loading ? 'جاري التحليل...' : 'تحليل العطل بالذكاء الاصطناعي'),
            ),
            const SizedBox(height: 16),
            Card(
              color: const Color(0xFF0C4A6E),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_result, style: const TextStyle(fontSize: 15, height: 1.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ميزة 7: كاشف التقطيع لكل سلندر (Mode $06)
class MisfirePage extends StatefulWidget {
  const MisfirePage({super.key});
  @override
  State<MisfirePage> createState() => _MisfirePageState();
}

class _MisfirePageState extends State<MisfirePage> {
  final ObdService _obd = ObdService();
  Map<String, int> _data = {};
  bool _loading = false;
  String _note = 'اضغط فحص لقراءة عدادات التقطيع (Mode \$06).';

  Future<void> _scan() async {
    if (!_obd.isConnected) {
      setState(() => _note = 'يرجى الاتصال بالقطعة أو تفعيل وضع المحاكاة أولاً.');
      return;
    }
    setState(() {
      _loading = true;
      _note = 'جاري فحص السلندرات...';
    });
    final res = await _obd.readMisfireCounters();
    setState(() {
      _data = res;
      _loading = false;
      _note = res.isEmpty
          ? 'السيارة أو القطعة الحالية لا تدعم Mode \$06.'
          : 'تمت قراءة عدادات التقطيع بنجاح.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('كاشف التقطيع (Mode \$06)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(_note, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _loading ? null : _scan,
              icon: const Icon(Icons.search),
              label: const Text('فحص عدادات السلندرات'),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                children: _data.entries.map((e) {
                  final bad = e.value > 5;
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        bad ? Icons.warning : Icons.check_circle,
                        color: bad ? Colors.redAccent : Colors.greenAccent,
                      ),
                      title: Text(e.key, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(bad
                          ? 'تقطيع مرتفع (${e.value}) — افحص البلك أو الكويل'
                          : 'سليم (تقطيع: ${e.value})'),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ميزة 12: نظام ملفات السيارات (Multi-Car Garage)
class GaragePage extends StatefulWidget {
  const GaragePage({super.key});
  @override
  State<GaragePage> createState() => _GaragePageState();
}

class _GaragePageState extends State<GaragePage> {
  final ObdService _obd = ObdService();
  final _nameCtrl = TextEditingController();
  List> _cars = [];

  @override
  void initState() {
    super.initState();
    _loadCars();
  }

  Future<void> _loadCars() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('garage_cars');
    if (raw != null) {
      setState(() => _cars = List>.from(json.decode(raw)));
    }
  }

  Future<void> _saveCurrentCar() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final vin = _obd.isConnected ? await _obd.readVin() : 'غير متصل';
    final codes = _obd.isConnected
        ? (await _obd.readEngineDtcs()).map((e) => e.code).toList()
        : <String>[];

    _cars.insert(0, {
      'name': name,
      'vin': vin,
      'codes': codes,
      'date': DateTime.now().toString().substring(0, 16),
    });

    final p = await SharedPreferences.getInstance();
    await p.setString('garage_cars', json.encode(_cars));
    _nameCtrl.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('كراج السيارات (Garage)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم السيارة (مثال: سيارتي الخاصة)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _saveCurrentCar, child: const Text('حفظ')),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _cars.isEmpty
                  ? const Center(child: Text('لا توجد سيارات محفوظة بعد.'))
                  : ListView.builder(
                      itemCount: _cars.length,
                      itemBuilder: (_, i) {
                        final c = _cars[i];
                        final codes = List<String>.from(c['codes'] ?? []);
                        return Card(
                          child: ListTile(
                            title: Text(c['name'] ?? ''),
                            subtitle: Text(
                              'VIN: ${c['vin']}\nالأعطال: ${codes.isEmpty ? "لا توجد" : codes.join(", ")}\nالتاريخ: ${c['date']}',
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete, color: Colors.redAccent),
                              onPressed: () async {
                                _cars.removeAt(i);
                                final p = await SharedPreferences.getInstance();
                                await p.setString('garage_cars', json.encode(_cars));
                                setState(() {});
                              },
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

/// ميزة 14: مراقب الحرارة والفولتية الصوتي الذكي (Voice Alerts)
class VoiceAlertPage extends StatefulWidget {
  const VoiceAlertPage({super.key});
  @override
  State<VoiceAlertPage> createState() => _VoiceAlertPageState();
}

class _VoiceAlertPageState extends State<VoiceAlertPage> {
  final ObdService _obd = ObdService();
  final FlutterTts _tts = FlutterTts();
  Timer? _timer;
  bool _active = false;
  int _temp = 0;
  String _volt = '0.0V';
  DateTime _lastAlert = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _tts.setLanguage('ar');
    _tts.setSpeechRate(0.45);
  }

  void _toggle() {
    if (_active) {
      _timer?.cancel();
      setState(() => _active = false);
      return;
    }
    if (!_obd.isConnected) return;
    setState(() => _active = true);
    _timer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final t = await _obd.readCoolantTemp();
      final vStr = await _obd.readVoltage();
      final v = double.tryParse(vStr.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 14.0;
      if (!mounted) return;
      setState(() {
        _temp = t;
        _volt = vStr;
      });

      final now = DateTime.now();
      if (now.difference(_lastAlert).inSeconds >= 15) {
        if (t >= 102) {
          _lastAlert = now;
          await _tts.speak('تحذير! حرارة المحرك مرتفعة، $t درجة.');
        } else if (v > 0 && v < 11.8) {
          _lastAlert = now;
          await _tts.speak('تحذير! فولتية البطارية منخفضة جداً.');
        }
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مراقب الحرارة الصوتي')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _active ? Icons.record_voice_over : Icons.voice_over_off,
                size: 72,
                color: _active ? Colors.greenAccent : Colors.white54,
              ),
              const SizedBox(height: 16),
              Text('الحرارة: $_temp °C  |  الفولت: $_volt', style: const TextStyle(fontSize: 22)),
              const SizedBox(height: 8),
              const Text(
                'ينطق تنبيهاً صوتياً بالعربي عند ارتفاع الحرارة فوق 102°C أو هبوط البطارية تحت 11.8V.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _toggle,
                icon: Icon(_active ? Icons.stop : Icons.play_arrow),
                label: Text(_active ? 'إيقاف المراقبة الصوتية' : 'تشغيل المراقبة الصوتية'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _tts.speak('نظام التنبيه الصوتي في فكرت كار جيكر يعمل بنجاح.'),
                icon: const Icon(Icons.volume_up),
                label: const Text('تجربة الصوت'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
