class AppUser {
  final int id;
  final String username;
  final String email;
  final String fullName;
  final DateTime? dateJoined;

  const AppUser({
    required this.id,
    required this.username,
    required this.email,
    this.fullName = '',
    this.dateJoined,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: (json['id'] as num?)?.toInt() ?? 0,
        username: json['username']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        fullName: json['full_name']?.toString() ?? '',
        dateJoined: DateTime.tryParse(json['date_joined']?.toString() ?? ''),
      );

  String get displayName => fullName.trim().isNotEmpty ? fullName.trim() : username;
}
