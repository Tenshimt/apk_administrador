DateTime parseServerTime(String s) {
  final hasZone = RegExp(r'(Z|[+-]\d\d:?\d\d)$').hasMatch(s);
  return DateTime.parse(hasZone ? s : '${s}Z').toLocal();
}
