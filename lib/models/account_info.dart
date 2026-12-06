/// Basic account details returned by `/account/status`.
class AccountInfo {
  const AccountInfo({
    required this.uid,
    required this.login,
    required this.displayName,
    required this.hasPlus,
  });

  final int uid;
  final String login;
  final String displayName;
  final bool hasPlus;

  factory AccountInfo.fromStatusJson(Map<String, dynamic> result) {
    final account = result['account'] as Map<String, dynamic>? ?? const {};
    final plus = result['plus'] as Map<String, dynamic>? ?? const {};

    final uidRaw = account['uid'];
    final uid = uidRaw is int ? uidRaw : int.tryParse('$uidRaw') ?? 0;

    final login = (account['login'] as String?) ?? '';
    final fullName = (account['fullName'] as String?)?.trim();
    final displayNameField = (account['displayName'] as String?)?.trim();
    final displayName = (displayNameField != null && displayNameField.isNotEmpty)
        ? displayNameField
        : (fullName != null && fullName.isNotEmpty)
            ? fullName
            : (login.isNotEmpty ? login : 'Пользователь');

    final hasPlus = (plus['hasPlus'] as bool?) ?? false;

    return AccountInfo(
      uid: uid,
      login: login,
      displayName: displayName,
      hasPlus: hasPlus,
    );
  }
}
