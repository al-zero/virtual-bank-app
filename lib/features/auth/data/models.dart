import 'package:equatable/equatable.dart';

class UserProfile extends Equatable {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.mobile,
    required this.status,
    required this.tier,
    required this.emailVerified,
    required this.mobileVerified,
    this.pinSet = false,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: (json['id'] as num).toInt(),
    fullName: json['fullName'] as String,
    email: json['email'] as String,
    mobile: json['mobile'] as String,
    status: json['status'] as String,
    tier: json['tier'] as String,
    emailVerified: json['emailVerified'] as bool,
    mobileVerified: json['mobileVerified'] as bool,
    pinSet: json['pinSet'] as bool? ?? false,
  );

  final int id;
  final String fullName;
  final String email;
  final String mobile;
  final String status;
  final String tier;
  final bool emailVerified;
  final bool mobileVerified;

  /// Whether a transaction PIN exists; transfers need one.
  final bool pinSet;

  @override
  List<Object?> get props => [id, fullName, email, mobile, status, tier, emailVerified, mobileVerified, pinSet];
}
