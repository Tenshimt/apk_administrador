enum Role { owner, admin, cashier, viewer }

extension RoleX on Role {
  static Role parse(String? v) => Role.values.firstWhere((r) => r.name == v, orElse: () => Role.viewer);

  String get label => switch (this) {
        Role.owner => 'Dueño',
        Role.admin => 'Administrador',
        Role.cashier => 'Cajero',
        Role.viewer => 'Solo lectura',
      };

  bool get isPrivileged => this == Role.owner || this == Role.admin;
  bool get canManageProducts => isPrivileged;
  bool get canAdjustStock => isPrivileged;
  bool get canSell => this != Role.viewer;
  bool get canCollect => this != Role.viewer;
  bool get canCancelSale => isPrivileged;
  bool get canSeeProfit => isPrivileged;
  bool get canCreateClient => this != Role.viewer;
}
