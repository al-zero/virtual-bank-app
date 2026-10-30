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
      );

  final int id;
  final String fullName;
  final String email;
  final String mobile;
  final String status;
  final String tier;
  final bool emailVerified;
  final bool mobileVerified;

  @override
  List<Object?> get props => [id, fullName, email, mobile, status, tier, emailVerified, mobileVerified];
}

class AccountInfo extends Equatable {
  const AccountInfo({
    required this.accountNumber,
    required this.currency,
    required this.status,
    required this.balance,
  });

  factory AccountInfo.fromJson(Map<String, dynamic> json) => AccountInfo(
        accountNumber: json['accountNumber'] as String,
        currency: json['currency'] as String,
        status: json['status'] as String,
        balance: (json['balance'] as num).toDouble(),
      );

  final String accountNumber;
  final String currency;
  final String status;

  /// Display only. Money maths always happens on the server.
  final double balance;

  @override
  List<Object?> get props => [accountNumber, currency, status, balance];
}
