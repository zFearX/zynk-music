enum AuthMethod {
  guest,
  google,
  phone;

  String get label => switch (this) {
        AuthMethod.guest => 'Convidado',
        AuthMethod.google => 'Google',
        AuthMethod.phone => 'Telefone',
      };

  static AuthMethod fromString(String value) {
    return AuthMethod.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AuthMethod.guest,
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.displayName,
    this.email,
    this.phone,
    this.photoUrl,
    required this.authMethod,
    required this.createdAt,
  });

  final String id;
  final String displayName;
  final String? email;
  final String? phone;
  final String? photoUrl;
  final AuthMethod authMethod;
  final DateTime createdAt;

  bool get canSyncCloud => authMethod != AuthMethod.guest;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'ZM';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String get subtitle => switch (authMethod) {
        AuthMethod.guest => 'Modo Convidado',
        AuthMethod.google => email ?? 'Conta Google conectada',
        AuthMethod.phone => phone ?? 'Telefone verificado',
      };

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'displayName': displayName,
      'email': email,
      'phone': phone,
      'photoUrl': photoUrl,
      'authMethod': authMethod.name,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: (json['id'] as String?) ?? '',
      displayName: (json['displayName'] as String?) ?? 'Usuário',
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      photoUrl: json['photoUrl'] as String?,
      authMethod:
          AuthMethod.fromString((json['authMethod'] as String?) ?? 'guest'),
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}
