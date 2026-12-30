import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/home_screen.dart';
import 'screens/live_dashboard_screen.dart';
import 'screens/modules_screen.dart';
import 'screens/tools_screen.dart';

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
