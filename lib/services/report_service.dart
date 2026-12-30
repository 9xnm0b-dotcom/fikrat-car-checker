import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../models/dtc_code.dart';

class ReportService {
  /// ميزة 11: تصدير تقرير فحص PDF عربي احترافي
  static Future<void> exportPdfReport({
    required String vin,
    required List<DtcCode> codes,
    required String summary,
  }) async {
    final pdf = pw.Document();
    final font = await PdfGoogleFonts.cairoRegular();
    final fontBold = await PdfGoogleFonts.cairoBold();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: const pw.BoxDecoration(color: PdfColors.blueGrey900),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('فكرت كار جيكر - تقرير فحص سيارة',
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 18, fontWeight: pw.FontWeight.bold)),
                pw.Text(DateTime.now().toString().substring(0, 16),
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 11)),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text('رقم الشاصي (VIN): $vin', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Text('ملخص التشخيص: $summary', style: const pw.TextStyle(fontSize: 12)),
          pw.SizedBox(height: 16),
          pw.Text('قائمة الأعطال المكتشفة (${codes.length}):',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          if (codes.isEmpty)
            pw.Text('السيارة سليمة ولا توجد أعطال مسجلة.',
                style: const pw.TextStyle(color: PdfColors.green700, fontSize: 13))
          else
            ...codes.map((c) => pw.Container(
                  margin: const pw.EdgeInsets.only(bottom: 8),
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('${c.code} - ${c.title}',
                          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                      pw.Text('الخطورة: ${c.severity} | الخلاصة: ${c.simple}',
                          style: const pw.TextStyle(fontSize: 11)),
                    ],
                  ),
                )),
        ],
      ),
    );

    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: 'fikrat_report_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  /// ميزة 13: حفظ ملف الصندوق الأسود CSV ومشاركته
  static Future<String> saveAndShareCsv(List<String> rows) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/fikrat_log_${DateTime.now().millisecondsSinceEpoch}.csv');
    final content = ['time,rpm,speed,temp,voltage', ...rows].join('\n');
    await file.writeAsString(content);
    await Share.shareXFiles([XFile(file.path)], text: 'سجل قراءات فكرت كار جيكر (CSV)');
    return file.path;
  }

  /// ميزة 20: مشاركة بطاقة العطل السريعة
  static Future<void> shareFaultCard(DtcCode c) async {
    final text = '''
🚗 فكرت كار جيكر - بطاقة عطل
━━━━━━━━━━━━━━
• الكود: ${c.code}
• العطل: ${c.title}
• الخطورة: ${c.severity}
• الخلاصة: ${c.simple}
• الأسباب: ${c.causes}
━━━━━━━━━━━━━━
تم الفحص بواسطة تطبيق فكرت كار جيكر
''';
    await Share.share(text);
  }
}
