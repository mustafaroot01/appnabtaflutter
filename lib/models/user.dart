class User {
  final int id;
  final String name;
  final String phone;
  final String? email;
  final String role;
  final String status;
  final String? avatar;
  final Map<String, dynamic>? accountType;
  final Map<String, dynamic>? governorate;
  final Map<String, dynamic>? district;

  User({
    required this.id,
    required this.name,
    required this.phone,
    this.email,
    required this.role,
    required this.status,
    this.avatar,
    this.accountType,
    this.governorate,
    this.district,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'],
      name: json['name'] ?? '',
      phone: json['phone'] ?? '',
      email: json['email'],
      role: json['role'] ?? 'citizen',
      status: json['status'] ?? 'active',
      avatar: json['avatar'],
      accountType: json['account_type'],
      governorate: json['governorate'],
      district: json['district'],
    );
  }
}
