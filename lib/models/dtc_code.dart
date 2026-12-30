class DtcCode {
  final String code;
  final String title;
  final String simple;
  final String severity;
  final String causes;

  DtcCode({
    required this.code,
    required this.title,
    required this.simple,
    required this.severity,
    required this.causes,
  });

  factory DtcCode.fromMap(String code, Map<String, dynamic>? data) {
    return DtcCode(
      code: code,
      title: data?['title'] ?? 'كود عطل غير مسجل في القاعدة المحلية',
      simple: data?['simple'] ?? 'يُنصح بفحص الكود بدقة لدى فني مختص.',
      severity: data?['severity'] ?? 'غير محددة',
      causes: data?['causes'] ?? 'قد يكون السبب حساساً أو مشكلة في الظفيرة.',
    );
  }
}
