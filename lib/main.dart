import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/home_screen.dart';
import 'screens/live_dashboard_screen.dart';
import 'screens/modules_screen.dart';
import 'screens/tools_screen.dart';
import 'services/obd_service.dart';
import 'services/ota_service.dart';

void main() {
  runApp(const ObdArabProApp());
}

class ObdArabProApp extends StatelessWidget {
  const ObdArabProApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'فكرت كار جيكر',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'IQ'),
      supportedLocales: const [Locale('ar', 'IQ')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00B4D8),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        cardTheme: const CardTheme(color: Color(0xFF1E293B)),
      ),
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  final List<Widget> _screens = const [
    HomeScreen(),
    LiveDashboardScreen(),
    ModulesScreen(),
    ToolsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _autoOtaCheck();
  }

  Future<void> _autoOtaCheck() async {
    await ObdService().refreshDatabaseFromOta();
    final update = await OtaService.checkAppUpdate();
    if (update != null && mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('تحديث هوائي جديد (${update.version})'),
          content: Text(update.notes),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('لاحقاً'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('موافق'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _screens[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        backgroundColor: const Color(0xFF1E293B),
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), label: 'الفحص'),
          NavigationDestination(icon: Icon(Icons.speed), label: 'العدادات'),
          NavigationDestination(icon: Icon(Icons.memory), label: 'العقول'),
          NavigationDestination(icon: Icon(Icons.build), label: 'أدوات'),
        ],
      ),
    );
  }
}
