import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class OtaUpdateInfo {
  final String version;
  final int build;
  final String apkUrl;
  final String notes;

  OtaUpdateInfo({
    required this.version,
    required this.build,
    required this.apkUrl,
    required this.notes,
  });
}

class OtaService {
  static const int currentBuild = 2;
  static const String _baseRaw =
      'https://raw.githubusercontent.com/9xnm0b-dotcom/fikrat-car-checker/main';

  static const String _codesKey = 'ota_codes_ar_json';
  static const String _brandsKey = 'ota_brands_json';
  static const String _lastSyncKey = 'ota_last_sync';

  /// تحديث قواعد الأكواد والعقول تلقائياً عند توفر إنترنت
  static Future<bool> syncDatabases() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      bool updated = false;

      final codesRes = await http
          .get(Uri.parse('$_baseRaw/assets/codes_ar.json'))
          .timeout(const Duration(seconds: 6));
      if (codesRes.statusCode == 200 && codesRes.body.trim().startsWith('{')) {
        json.decode(codesRes.body); // تأكد من سلامة الـ JSON
        await prefs.setString(_codesKey, codesRes.body);
        updated = true;
      }

      final brandsRes = await http
          .get(Uri.parse('$_baseRaw/assets/brands.json'))
          .timeout(const Duration(seconds: 6));
      if (brandsRes.statusCode == 200 && brandsRes.body.trim().startsWith('[')) {
        json.decode(brandsRes.body);
        await prefs.setString(_brandsKey, brandsRes.body);
        updated = true;
      }

      if (updated) {
        await prefs.setString(
            _lastSyncKey, DateTime.now().toIso8601String().substring(0, 16));
      }
      return updated;
    } catch (_) {
      return false; // في حال عدم وجود إنترنت يبقى يشتغل Offline
    }
  }

  /// فحص وجود إصدار APK جديد
  static Future<OtaUpdateInfo?> checkAppUpdate() async {
    try {
      final res = await http
          .get(Uri.parse('$_baseRaw/version.json'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        final remoteBuild = (data['build'] ?? 0) as int;
        if (remoteBuild > currentBuild) {
          return OtaUpdateInfo(
            version: data['version']?.toString() ?? '',
            build: remoteBuild,
            apkUrl: data['apk_url']?.toString() ?? '',
            notes: data['notes']?.toString() ?? 'تحديث جديد متوفر.',
          );
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> getCachedCodes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_codesKey);
  }

  static Future<String?> getCachedBrands() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_brandsKey);
  }

  static Future<String> getLastSync() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastSyncKey) ?? 'النسخة المدمجة';
  }
}
