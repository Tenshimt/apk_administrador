import 'package:intl/intl.dart';

final _bs = NumberFormat.currency(locale: 'es_BO', symbol: 'Bs', decimalDigits: 2, customPattern: '\u00A4\u00A0#,##0.00');
final _qty = NumberFormat('#,##0.###', 'es_BO');

String bs(int? cents) => _bs.format((cents ?? 0) / 100);

String qty(num? v) => _qty.format(v ?? 0);

int? parseBsToCents(String text) {
  var t = text.trim().replaceAll(RegExp(r'[Bs\s]'), '');
  if (t.isEmpty) return null;
  if (t.contains(',') && t.contains('.')) {
    t = t.lastIndexOf(',') > t.lastIndexOf('.') ? t.replaceAll('.', '').replaceAll(',', '.') : t.replaceAll(',', '');
  } else {
    t = t.replaceAll(',', '.');
  }
  final v = double.tryParse(t);
  if (v == null || v < 0) return null;
  return (v * 100).round();
}

double? parseDecimal(String text) {
  final t = text.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  return double.tryParse(t);
}

String centsToInput(int? cents) => cents == null ? '' : (cents / 100).toStringAsFixed(2);
