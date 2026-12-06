class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.name,
    this.createdAt,
  });

  final String id;
  final String email;
  final String name;
  final DateTime? createdAt;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id'] as String,
      email: json['email'] as String,
      name: json['name'] as String,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'name': name,
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
      };
}

class AuthTokenResult {
  const AuthTokenResult({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final AuthUser user;

  factory AuthTokenResult.fromJson(Map<String, dynamic> json) {
    return AuthTokenResult(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
      user: AuthUser.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}

class IntegrationStatusInfo {
  const IntegrationStatusInfo({
    required this.connected,
    this.athleteId,
    this.status,
    this.lastSyncAt,
  });

  final bool connected;
  final String? athleteId;
  final String? status;
  final DateTime? lastSyncAt;

  factory IntegrationStatusInfo.fromJson(Map<String, dynamic> json) {
    return IntegrationStatusInfo(
      connected: json['connected'] == true,
      athleteId: json['athleteId'] as String?,
      status: json['status'] as String?,
      lastSyncAt: json['lastSyncAt'] != null
          ? DateTime.tryParse(json['lastSyncAt'].toString())
          : null,
    );
  }
}
