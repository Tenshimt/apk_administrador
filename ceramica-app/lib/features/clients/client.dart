enum ClientType { retail, distributor, contractor }

extension ClientTypeX on ClientType {
  static ClientType parse(String? v) => ClientType.values.firstWhere((t) => t.name == v, orElse: () => ClientType.retail);
  String get label => switch (this) {
        ClientType.retail => 'Minorista',
        ClientType.distributor => 'Distribuidor',
        ClientType.contractor => 'Constructor',
      };
}

class Client {
  final String id;
  final String fullName;
  final String? phone;
  final String? email;
  final ClientType type;
  final int? creditLimitCents;
  final int debtCents;

  Client.fromJson(Map<String, dynamic> j)
      : id = j['id'],
        fullName = j['full_name'],
        phone = j['phone'],
        email = j['email'],
        type = ClientTypeX.parse(j['client_type']),
        creditLimitCents = j['credit_limit_cents'],
        debtCents = j['debt_cents'] ?? 0;

  int? get availableCreditCents => creditLimitCents == null ? null : creditLimitCents! - debtCents;
}
