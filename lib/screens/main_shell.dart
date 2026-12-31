import 'all_modules_page.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'air_fuel_page.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../services/obd_service.dart';
import '../services/report_service.dart';
import '../widgets/gauge_widget.dart';
import 'o2_fuel_pages.dart';
import 'batch3_pages.dart';

class MainShell extends StatefulWidget {
  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  const MainShell({
    super.key,
    required this.isDarkMode,
    required this.onToggleTheme,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final ObdService _obd = ObdService();
  int _tabIndex = 0;

  // اختيار نوع السيارة قبل الفحص
  List _carProfiles = [];
  Map? _selectedCar;

  // قيم الجيجات الحية
  double _speed = 0;
  double _rpm = 0;
  double _temp = 0;
  double _volt = 12.6;
  Timer? _liveTimer;
  bool _liveRunning = false;

  @override
  void initState() {
    super.initState();
    _loadCarProfiles();
  }

  Future _loadCarProfiles() async {
    try {
      final raw = await rootBundle.loadString('assets/brands.json');
      final data = json.decode(raw);
      final List list = [];
      for (final sp in (data['special_profiles'] ?? [])) {
        list.add({
          'name': sp['name'] ?? '',
          'protocol': sp['protocol'] ?? '',
          'obd_location': sp['obd_location'] ?? '',
          'notes': sp['notes'] ?? '',
        });
      }
      for (final b in (data['brands'] ?? [])) {
        list.add({
          'name': b['name'] ?? '',
          'protocol': b['protocol'] ?? '',
          'obd_location': b['obd_location'] ?? '',
          'notes': 'فحص قياسي OBD-II لجميع موديلات ${b['name']}',
        });
      }
      if (mounted) {
        setState(() {
          _carProfiles = list;
          if (list.isNotEmpty) _selectedCar = list.first;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    super.dispose();
  }

  void _toggleLive() {
    if (_liveRunning) {
      _liveTimer?.cancel();
      setState(() => _liveRunning = false);
      return;
    }
    if (!_obd.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اتصل بالسيارة أو فعّل وضع المحاكاة أولاً')),
      );
      return;
    }
    setState(() => _liveRunning = true);
    _liveTimer = Timer.periodic(const Duration(milliseconds: 350), (_) async {
      final spd = await _obd.readSpeed();
      final rpm = await _obd.readRpm();
      final tmp = await _obd.readCoolantTemp();
      final vStr = await _obd.readVoltage();
      final v = double.tryParse(vStr.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0.0;
      if (!mounted) return;
      setState(() {
        _speed = spd.toDouble();
        _rpm = rpm.toDouble();
        _temp = tmp.toDouble();
        _volt = v;
      });
    });
  }

  void _enableDemo() {
    _obd.demoMode = true;
    _obd.isConnected = true;
    setState(() {});
    if (!_liveRunning) _toggleLive();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تفعيل وضع المحاكاة التجريبي')),
    );
  }

  Future<void> _quickScan() async {
    if (!_obd.isConnected) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى الاتصال بالقطعة أو تفعيل المحاكاة أولاً')),
      );
      return;
    }
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    final codes = await _obd.readEngineDtcs();
    if (!mounted) return;
    Navigator.pop(context);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              codes.isEmpty ? 'السيارة سليمة ولا توجد أعطال' : 'الأعطال المكتشفة (${codes.length})',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (codes.isEmpty)
              const Icon(Icons.verified, color: Colors.greenAccent, size: 54)
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: codes.map((c) => Card(
                    child: ListTile(
                      title: Text('${c.code} - ${c.title}'),
                      subtitle: Text(c.simple),
                      trailing: IconButton(
                        icon: const Icon(Icons.share),
                        onPressed: () => ReportService.shareFaultCard(c),
                      ),
                    ),
                  )).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _gridCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF151C28) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeTab() {
    final connected = _obd.isConnected;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // بطاقة حالة الاتصال
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: connected
                  ? [const Color(0xFF065F46), const Color(0xFF047857)]
                  : [const Color(0xFF1E293B), const Color(0xFF0F172A)],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              Icon(
                connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                color: Colors.white,
                size: 32,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      connected ? 'متصل بالسيارة' : 'غير متصل بالقطعة',
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      connected ? 'البيانات الحية جاهزة' : 'اضغط محاكاة أو اتصل بـ OBD',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                onPressed: _enableDemo,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black87,
                ),
                child: const Text('محاكاة'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_carProfiles.isNotEmpty)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'اختر نوع السيارة قبل بدء الفحص:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    value: _selectedCar == null ? 0 : _carProfiles.indexOf(_selectedCar),
                    isExpanded: true,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    items: List.generate(_carProfiles.length, (i) {
                      return DropdownMenuItem<int>(
                        value: i,
                        child: Text(
                          _carProfiles[i]['name'] ?? '',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }),
                    onChanged: (i) {
                      if (i != null) setState(() => _selectedCar = _carProfiles[i]);
                    },
                  ),
                  if (_selectedCar != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '📍 مكان الفيشة: ${_selectedCar!['obd_location']}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '⚙️ ${_selectedCar!['notes']}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),

        // الجيجات التفاعلية (السرعة + RPM)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Expanded(
              child: RadialGauge(
                title: 'السرعة',
                value: _speed,
                min: 0,
                max: 240,
                unit: 'km/h',
                activeColor: Colors.cyanAccent,
                dangerStart: 160,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: RadialGauge(
                title: 'دورات المحرك',
                value: _rpm,
                min: 0,
                max: 8000,
                unit: 'RPM',
                activeColor: Colors.amberAccent,
                dangerStart: 6200,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // الجيجات التفاعلية (الحرارة + الفولتية)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Expanded(
              child: RadialGauge(
                title: 'الحرارة',
                value: _temp,
                min: 0,
                max: 130,
                unit: '°C',
                activeColor: Colors.greenAccent,
                dangerStart: 102,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: RadialGauge(
                title: 'البطارية',
                value: _volt,
                min: 9,
                max: 16,
                unit: 'V',
                activeColor: Colors.lightBlueAccent,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // أزرار التحكم السريعة
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _quickScan,
                icon: const Icon(Icons.search),
                label: const Text('فحص السيارة الآن'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              onPressed: _toggleLive,
              icon: Icon(_liveRunning ? Icons.pause : Icons.play_arrow),
              label: Text(_liveRunning ? 'إيقاف' : 'تشغيل'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDiagnosticsTab() {
    return GridView.count(
      padding: const EdgeInsets.all(16),
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.0,
      children: [
        _gridCard(
          title: 'جميع العقول (8 أنظمة)',
          subtitle: 'المحرك، الجير، ABS، SRS، BCM، AC، العدادات، الستيرن',
          icon: Icons.memory,
          color: Colors.deepPurpleAccent,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AllModulesPage())),
        ),
        _gridCard(
          title: 'الهواء والخليط (AFR)',
          subtitle: 'MAF + البخاخات + نوع الخليط',
          icon: Icons.air,
          color: Colors.lightBlueAccent,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AirFuelPage())),
        ),
        _gridCard(
          title: 'الميكانيكي الذكي',
          subtitle: 'تحليل الأعطال عبر Gemini AI',
          icon: Icons.auto_awesome,
          color: Colors.amberAccent,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiMechanicPage())),
        ),
        _gridCard(
          title: 'كاشف التقطيع',
          subtitle: 'فحص السلندرات Mode \$06',
          icon: Icons.speed,
          color: Colors.redAccent,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MisfirePage())),
        ),
        _gridCard(
          title: 'فحص دبة التلوث',
          subtitle: 'رسم حي لحساسات O2',
          icon: Icons.show_chart,
          color: Colors.greenAccent,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const O2GraphPage())),
        ),
        _gridCard(
          title: 'فحص الشراء',
          subtitle: 'كشف تصفير الأعطال',
          icon: Icons.verified_user,
          color: Colors.cyanAccent,
          onTap: _quickScan,
        ),
      ],
    );
  }

  Widget _buildToolsTab() {
    return GridView.count(
      padding: const EdgeInsets.all(16),
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.0,
      children: [
        _gridCard(
          title: 'صرفية الوقود',
          subtitle: 'تكلفة الرحلة بالدينار',
          icon: Icons.local_gas_station,
          color: Colors.amberAccent,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FuelTripPage())),
        ),
        _gridCard(
          title: 'الصندوق الأسود',
          subtitle: 'تسجيل القراءات CSV',
          icon: Icons.analytics,
          color: Colors.cyanAccent,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DataLoggerPage())),
        ),
        _gridCard(
          title: 'المراقب الصوتي',
          subtitle: 'تنبيه حرارة وفولت بالعربي',
          icon: Icons.record_voice_over,
          color: Colors.greenAccent,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VoiceAlertPage())),
        ),
        _gridCard(
          title: 'تقرير PDF عربي',
          subtitle: 'تصدير ومشاركة الفحص',
          icon: Icons.picture_as_pdf,
          color: Colors.redAccent,
          onTap: () async {
            final vin = _obd.isConnected ? await _obd.readVin() : 'غير متصل';
            final codes = _obd.isConnected ? await _obd.readEngineDtcs() : [];
            await ReportService.exportPdfReport(
              vin: vin,
              codes: List.from(codes),
              summary: _obd.analyzeRootCause(List.from(codes)),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildHomeTab(),
      _buildDiagnosticsTab(),
      _buildToolsTab(),
      const GaragePage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fikrat AutoDiag'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'تبديل الثيم',
            icon: Icon(widget.isDarkMode ? Icons.light_mode : Icons.dark_mode),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: Color(0xFF0C4A6E)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(Icons.directions_car_filled, color: Colors.white, size: 42),
                  SizedBox(height: 8),
                  Text('Fikrat AutoDiag', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('فحص وتشخيص السيارات الذكي', style: TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
            ),
            ListTile(
              leading: Icon(widget.isDarkMode ? Icons.light_mode : Icons.dark_mode),
              title: Text(widget.isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن'),
              onTap: () {
                Navigator.pop(context);
                widget.onToggleTheme();
              },
            ),
            ListTile(
              leading: const Icon(Icons.cloud_download),
              title: const Text('تحديث قاعدة البيانات (OTA)'),
              onTap: () async {
                Navigator.pop(context);
                await _obd.refreshDatabaseFromOta();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم التحقق من تحديثات الأكواد')),
                );
              },
            ),
          ],
        ),
      ),
      body: SafeArea(child: pages[_tabIndex]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.speed), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.troubleshoot), label: 'التشخيص'),
          NavigationDestination(icon: Icon(Icons.grid_view), label: 'الأدوات'),
          NavigationDestination(icon: Icon(Icons.garage), label: 'كراجي'),
        ],
      ),
    );
  }
}
