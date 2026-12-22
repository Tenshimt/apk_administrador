import 'package:ceramica_app/core/api_exception.dart';
import 'package:ceramica_app/core/ids.dart';
import 'package:ceramica_app/core/money.dart';
import 'package:ceramica_app/core/time.dart';
import 'package:ceramica_app/features/auth/register_page.dart';
import 'package:ceramica_app/features/inventory/product.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('es_BO'));

  test('montos en bolivianos', () {
    expect(parseBsToCents('85'), 8500);
    expect(parseBsToCents('85,50'), 8550);
    expect(parseBsToCents('1.234,56'), 123456);
    expect(parseBsToCents('1,234.56'), 123456);
    expect(parseBsToCents('Bs 12.3'), 1230);
    expect(parseBsToCents('abc'), isNull);
    expect(parseBsToCents('-5'), isNull);
    expect(bs(123456), contains('Bs'));
    expect(bs(123456), contains('1.234,56'));
  });

  test('cajas completas a partir de m²', () {
    expect(boxesForM2(10, 1.44), 7);
    expect(boxesForM2(1.44, 1.44), 1);
    expect(boxesForM2(1.45, 1.44), 2);
    expect(boxesForM2(14.4, 1.44), 10);
  });

  test('errores del backend en español', () {
    expect(ApiException('Invalid credentials', status: 401).message, contains('incorrectos'));
    expect(ApiException('Credit limit exceeded. Limit: 10000, current debt: 0, new balance: 20000', status: 400).message,
        contains('límite de crédito'));
    expect(ApiException("Insufficient stock for 'Piso': available=3.000, requested=5", status: 400).message,
        'Stock insuficiente de Piso: hay 3, se piden 5.');
    expect(ApiException('network: x').message, contains('conectar'));
    expect(ApiException('Validation error', status: 422, fieldErrors: [
      {'loc': ['body', 'owner_email'], 'msg': 'bad'}
    ]).message, 'Revisa el correo.');
  });

  test('código de tienda', () {
    expect(slugify('Cerámica El Alto Ñuñoa'), 'ceramica-el-alto-nunoa');
    expect(slugify('  Tienda #1 '), 'tienda-1');
  });

  test('ids únicos con formato uuid', () {
    final a = newId(), b = newId();
    expect(a, isNot(b));
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(a), isTrue);
  });

  test('horas del servidor sin zona se leen como UTC', () {
    final a = parseServerTime('2026-12-22 04:26:00');
    final b = parseServerTime('2026-12-22T04:26:00+00:00');
    expect(a.toUtc(), b.toUtc());
    expect(a.toUtc().hour, 4);
  });
}
