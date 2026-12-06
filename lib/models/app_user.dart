class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.university,
  });

  final String id;
  final String name;
  final String email;
  final String role;
  final String? university;

  bool get isProvider => role == 'provider';

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Driver',
      email: json['email'] as String? ?? '',
      role: json['role'] as String? ?? 'driver',
      university: json['university'] as String?,
    );
  }
}

class AuthSession {
  const AuthSession({required this.user, required this.token});

  final AppUser user;
  final String token;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
      token: json['token'] as String,
    );
  }
}
