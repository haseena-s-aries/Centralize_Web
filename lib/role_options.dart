const List<String> appRoleOptions = <String>[
  'Admin',
  'Sr Manager',
  'Manager',
  'User',
];

String normalizeAppRole(String? role) {
  final value = (role ?? '').trim();
  for (final allowed in appRoleOptions) {
    if (allowed.toLowerCase() == value.toLowerCase()) return allowed;
  }
  return 'User';
}
