import 'package:flutter/material.dart';
import '../services/obd_service.dart';

class AllModulesPage extends StatefulWidget {
  const AllModulesPage({super.key});

  @override
  State<AllModulesPage> createState() => _AllModulesPageState();
}

class _AllModulesPageState extends State<AllModulesPage> {
  final ObdService _obd = ObdService();
  bool _scanning = false;
  String _currentScanning = '';

  final List> _modules = [
    {
      'id': 'ecm',
      'name': 'عقل المحرك (ECM / PCM)',
      'header': '7E0',
      'cmd': '03',
      'clearCmd': '04',
      'desc': 'الاحتراق، البخاخات، الحساسات، لمبة التشيك',
    },
    {
      'id': 'tcm',
      'name': 'عقل الجير / ناقل الحركة (TCM)',
      'header': '7E1',
      'cmd': '03',
      'clearCmd': '04',
      'desc': 'التبديلات، حساسات السرعة، ضغط زيت الجير',
    },
    {
      'id': 'abs',
      'name': 'عقل الفرامل (ABS / ESC)',
      'header': '7B0',
      'cmd': '1902AF',
      'clearCmd': '14FFFFFF',
      'desc': 'حساسات الإطارات، مانع الانغلاق، الثبات الإلكتروني',
    },
    {
      'id': 'srs',
      'name': 'عقل الوسائد الهوائية (SRS / Airbag)',
      'header': '7D2',
      'cmd': '1902AF',
      'clearCmd': '14FFFFFF',
      'desc': 'الإيرباكات، شدادات الأحزمة، حساسات التصادم',
    },
    {
      'id': 'bcm',
      'name': 'عقل الهيكل والكهربائيات (BCM)',
      'header': '7A0',
      'cmd': '1902AF',
      'clearCmd': '14FFFFFF',
      'desc': 'السنتر لوك، الأضواء، النوافذ، المساحات',
    },
    {
      'id': 'hvac',
      'name': 'عقل التبريد والتكييف (HVAC / A/C)',
      'header': '7C4',
      'cmd': '1902AF',
      'clearCmd': '14FFFFFF',
      'desc': 'الكمبريسور، حساسات الحرارة الداخلية، المراوح',
    },
    {
      'id': 'cluster',
      'name': 'عقل لوحة العدادات (Cluster / IC)',
      'header': '7C0',
      'cmd': '1902AF',
      'clearCmd': '14FFFFFF',
      'desc': 'العدادات، لمبات التحذير، شاشة المعلومات',
    },
    {
      'id': 'eps',
      'name': 'عقل التوجيه الكهربائي (EPS)',
      'header': '7A1',
      'cmd': '1902AF',
      'clearCmd': '14FFFFFF',
      'desc': 'موتور الستيرن الكهربائي، حساس زاوية المقود',
    },
  ];

  final Map<String, Map<String, dynamic>> _results = {};

  Future<void> _scanAllModules() async {
    if (!_obd.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اتصل بالسيارة أو فعّل وضع المحاكاة أولاً')),
      );
      return;
    }

    setState(() {
      _scanning = true;
      _results.clear();
    });

    for (final mod in _modules) {
      if (!mounted) break;
      final id = mod['id']!;
      setState(() => _currentScanning = mod['name']!);

      try {
        if (_obd.demoMode) {
          await Future.delayed(const Duration(milliseconds: 280));
          if (id == 'ecm') {
            _results[id] = {
              'status': 'fault',
              'codes': ['P0171', 'P0300'],
              'note': 'تم العثور على عطلين في المحرك (محاكاة)',
            };
          } else if (id == 'tcm' || id == 'abs' || id == 'hvac') {
            _results[id] = {
              'status': 'ok',
              'codes': <String>[],
              'note': 'سليم ولا توجد أعطال',
            };
          } else {
            _results[id] = {
              'status': 'ok',
              'codes': <String>[],
              'note': 'متصل وسليم (وضع المحاكاة)',
            };
          }
        } else {
          final codes = await _obd.readModuleDtcs(mod['header']!, mod['cmd']!);
          if (codes.isEmpty) {
            _results[id] = {
              'status': 'ok',
              'codes': <String>[],
              'note': 'لا توجد أعطال مسجلة',
            };
          } else {
            _results[id] = {
              'status': 'fault',
              'codes': codes.map((c) => c.code).toList(),
              'note': 'تم العثور على ${codes.length} عطل',
            };
          }
        }
      } catch (_) {
        _results[id] = {
          'status': 'unsupported',
          'codes': <String>[],
          'note': 'غير مدعوم من السيارة أو قطعة الفحص',
        };
      }
      if (mounted) setState(() {});
    }

    // إعادة ضبط الـ Header إلى الوضع القياسي للمحرك بعد الانتهاء
    if (!_obd.demoMode) {
      await _obd.sendCommand('ATSH 7E0', timeoutMs: 1000);
    }

    if (mounted) {
      setState(() {
        _scanning = false;
        _currentScanning = '';
      });
    }
  }

  Future<void> _clearModule(Map<String, String> mod) async {
    if (!_obd.isConnected) return;
    if (_obd.demoMode) {
      setState(() {
        _results[mod['id']!] = {
          'status': 'ok',
          'codes': <String>[],
          'note': 'تم مسح الأعطال بنجاح (محاكاة)',
        };
      });
      return;
    }
    await _obd.sendCommand('ATSH ${mod['header']}', timeoutMs: 1200);
    await _obd.sendCommand(mod['clearCmd']!, timeoutMs: 2000);
    await _obd.sendCommand('ATSH 7E0', timeoutMs: 1000);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم إرسال أمر مسح الأعطال إلى ${mod['name']}')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: const Text('فحص جميع العقول (8 أنظمة)')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _scanning ? null : _scanAllModules,
                icon: _scanning
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.radar),
                label: Text(
                  _scanning
                      ? 'جاري فحص: $_currentScanning'
                      : 'بدء فحص جميع العقول الآن',
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: _modules.length,
              itemBuilder: (context, i) {
                final mod = _modules[i];
                final res = _results[mod['id']!];
                final status = res?['status'];
                final List codes = res?['codes'] ?? [];

                Color badgeColor = Colors.grey;
                IconData badgeIcon = Icons.help_outline;
                if (status == 'ok') {
                  badgeColor = Colors.greenAccent;
                  badgeIcon = Icons.check_circle;
                } else if (status == 'fault') {
                  badgeColor = Colors.redAccent;
                  badgeIcon = Icons.warning_amber_rounded;
                } else if (status == 'unsupported') {
                  badgeColor = Colors.orangeAccent;
                  badgeIcon = Icons.info_outline;
                }

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  color: isDark ? const Color(0xFF151C28) : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: status == 'fault'
                          ? Colors.redAccent.withOpacity(0.6)
                          : (isDark ? Colors.white10 : Colors.black12),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(badgeIcon, color: badgeColor, size: 26),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    mod['name']!,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  Text(
                                    mod['desc']!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark ? Colors.white60 : Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '0x${mod['header']}',
                              style: const TextStyle(fontSize: 11, color: Colors.grey),
                            ),
                          ],
                        ),
                        if (res != null) ...[
                          const Divider(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  codes.isNotEmpty
                                      ? 'الأكواد: ${codes.join(", ")}'
                                      : res['note'].toString(),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: codes.isNotEmpty ? FontWeight.bold : FontWeight.normal,
                                    color: badgeColor,
                                  ),
                                ),
                              ),
                              if (status == 'fault')
                                TextButton.icon(
                                  onPressed: () => _clearModule(mod),
                                  icon: const Icon(Icons.delete_sweep, size: 18),
                                  label: const Text('مسح'),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
