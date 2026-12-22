class ApiException implements Exception {
  final int? status;
  final String raw;
  final String message;

  ApiException(this.raw, {this.status, List<dynamic>? fieldErrors})
      : message = fieldErrors != null && fieldErrors.isNotEmpty ? _fields(fieldErrors) : translateError(raw, status);

  @override
  String toString() => message;
}

final _rules = <(RegExp, String Function(Match))>[
  (RegExp(r'Invalid credentials'), (_) => 'Correo, contraseña o código de tienda incorrectos.'),
  (RegExp(r'Store not found'), (_) => 'No existe una tienda con ese código.'),
  (RegExp(r'Too many failed attempts'), (_) => 'Demasiados intentos fallidos. Espera un minuto e intenta de nuevo.'),
  (RegExp(r'Store slug already taken'), (_) => 'Ese código de tienda ya está en uso.'),
  (RegExp(r'Email already registered|already exists for this store', caseSensitive: false), (_) => 'Ese correo ya está registrado.'),
  (RegExp(r"SKU '(.+)' already exists"), (m) => 'Ya existe un producto con el código ${m[1]}.'),
  (RegExp(r"Insufficient stock for '(.+)': available=([\d.]+), requested=([\d.]+)"),
      (m) => 'Stock insuficiente de ${m[1]}: hay ${_n(m[2]!)}, se piden ${_n(m[3]!)}.'),
  (RegExp(r'Insufficient stock\. Available: ([\d.]+)'), (m) => 'Stock insuficiente: hay ${_n(m[1]!)}.'),
  (RegExp(r'Credit limit exceeded\. Limit: (\d+), current debt: (\d+), new balance: (\d+)'),
      (m) => 'Supera el límite de crédito del cliente (límite ${_bs(m[1]!)}, debe ${_bs(m[2]!)}, esta venta deja ${_bs(m[3]!)}).'),
  (RegExp(r'client_id is required'), (_) => 'Para vender a crédito o con pago parcial elige un cliente.'),
  (RegExp(r'Cannot cancel a sale with payments'), (_) => 'No se puede anular una venta que ya tiene pagos.'),
  (RegExp(r'Sale is already cancelled'), (_) => 'La venta ya está anulada.'),
  (RegExp(r'Payment exceeds balance\. Balance: (\d+)'), (m) => 'El pago supera el saldo pendiente (${_bs(m[1]!)}).'),
  (RegExp(r'Payment \((\d+)\) exceeds sum of unpaid sale balances \((\d+)\)'), (m) => 'El pago supera la deuda del cliente (${_bs(m[2]!)}).'),
  (RegExp(r'discount .*exceeds', caseSensitive: false), (_) => 'El descuento supera el subtotal.'),
  (RegExp(r"Product '(.+)' requires integer quantity"), (m) => '${m[1]} se vende solo en cantidades enteras.'),
  (RegExp(r'Concurrent', caseSensitive: false), (_) => 'Otro usuario modificó el mismo producto. Intenta de nuevo.'),
  (RegExp(r'Insufficient permissions|Required role'), (_) => 'No tienes permiso para esta acción.'),
  (RegExp(r'Invalid or expired'), (_) => 'Tu sesión expiró. Vuelve a iniciar sesión.'),
  (RegExp(r'Product .*not found'), (_) => 'El producto no existe.'),
  (RegExp(r'Client not found'), (_) => 'El cliente no existe.'),
  (RegExp(r'Sale not found'), (_) => 'La venta no existe.'),
  (RegExp(r'Validation error'), (_) => 'Revisa los datos ingresados.'),
  (RegExp(r'Internal server error'), (_) => 'Error interno del servidor.'),
];

const _fieldNames = {
  'owner_email': 'el correo',
  'email': 'el correo',
  'owner_password': 'la contraseña',
  'password': 'la contraseña',
  'store_slug': 'el código de tienda',
  'store_name': 'el nombre de la tienda',
  'owner_full_name': 'tu nombre',
  'full_name': 'el nombre',
  'sku': 'el código del producto',
  'name': 'el nombre',
  'price_cents': 'el precio',
  'quantity': 'la cantidad',
  'amount_cents': 'el monto',
};

String _fields(List<dynamic> errors) {
  final names = <String>{};
  for (final e in errors) {
    final loc = (e is Map ? e['loc'] as List? : null) ?? const [];
    final key = loc.isEmpty ? '' : '${loc.last}';
    names.add(_fieldNames[key] ?? key);
  }
  names.removeWhere((n) => n.isEmpty);
  if (names.isEmpty) return 'Revisa los datos ingresados.';
  return 'Revisa ${names.join(', ')}.';
}

String _n(String v) {
  final d = double.tryParse(v);
  if (d == null) return v;
  return d == d.roundToDouble() ? d.toInt().toString() : d.toString();
}

String _bs(String cents) {
  final c = int.tryParse(cents) ?? 0;
  return 'Bs ${(c / 100).toStringAsFixed(2)}';
}

String translateError(String raw, int? status) {
  for (final (re, fn) in _rules) {
    final m = re.firstMatch(raw);
    if (m != null) return fn(m);
  }
  if (status == null) return 'No se pudo conectar con el servidor.';
  if (status == 403) return 'No tienes permiso para esta acción.';
  if (status >= 500) return 'Error del servidor ($status).';
  return raw;
}
