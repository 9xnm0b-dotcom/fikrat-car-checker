import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/car_brand.dart';
import '../models/dtc_code.dart';
import '../services/obd_service.dart';

class ModulesScreen extends StatefulWidget {
  const ModulesScreen({super.key});

  @override
  State<ModulesScreen> createState() => _ModulesScreenState();
}

class _ModulesScreenState extends State<ModulesScreen> {
  final ObdService _obd = ObdService();
  List<CarBrand> _brands = [];
  CarBrand? _selected;
  bool _scanning = false;
  final Map<String, List<DtcCode>> _results = {};

  @override
  void initState() {
    super.initState();
    _loadBrands();
  }

  Future<void> _loadBrands() async {
    final raw = await rootBundle.loadString('assets/brands.json');
    final list = (json.decode(raw) as List).map((e) => CarBrand.fromJson(e)).toList();
    setState(() {
      _brands = list;
      _selected = list.isNotEmpty ? list.first : null;
    });
  }

  Future<void> _scanModule(EcuModule mod) async {
    if (!_obd.isConnected) return;
    setState(() => _scanning = true);
    final codes = await _obd.readModuleDtcs(mod.header, mod.cmd);
    setState(() {
      _results[mod.name] = codes;
      _scanning = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('فحص العقول الفرعية')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (_brands.isNotEmpty)
              DropdownButtonFormField<CarBrand>(
                value: _selected,
                decoration: const InputDecoration(labelText: 'اختر شركة السيارة', border: OutlineInputBorder()),
                items: _brands.map((b) => DropdownMenuItem(value: b, child: Text(b.name))).toList(),
                onChanged: (v) => setState(() {
                  _selected = v;
                  _results.clear();
                }),
              ),
            const SizedBox(height: 12),
            if (_scanning) const LinearProgressIndicator(),
            Expanded(
              child: ListView(
                children: (_selected?.modules ?? []).map((mod) {
                  final list = _results[mod.name];
                  return Card(
                    child: ListTile(
                      title: Text(mod.name),
                      subtitle: Text(
                        list == null
                            ? 'العنوان: ${mod.header}'
                            : list.isEmpty
                                ? 'سليم — لا توجد أعطال'
                                : 'الأعطال: ${list.map((e) => e.code).join(', ')}',
                      ),
                      trailing: ElevatedButton(
                        onPressed: _scanning ? null : () => _scanModule(mod),
                        child: const Text('فحص'),
                      ),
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
