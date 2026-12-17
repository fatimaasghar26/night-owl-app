import 'package:cloud_firestore/cloud_firestore.dart';

/// Profile document stored at users/{uid}.
class AppUser {
  final String uid;
  final String name;
  final String email;
  final String phone;
  final String organization;
  final bool verified;
  final String verifiedVia; // 'email' | 'phone'
  final int walksCompleted;
  final DateTime? createdAt;

  /// 'female' | 'male', taken from the CNIC's last digit. Used for
  /// same-gender matching; cannot be changed once set.
  final String gender;

  /// Only the last four CNIC digits are stored, for display.
  final String cnicLast4;

  const AppUser({
    required this.uid,
    required this.name,
    this.email = '',
    this.phone = '',
    this.organization = '',
    this.verified = false,
    this.verifiedVia = '',
    this.walksCompleted = 0,
    this.createdAt,
    this.gender = '',
    this.cnicLast4 = '',
  });

  /// Builds a user from the public users/{uid} document. Pass [private] (the
  /// owner-only users/{uid}/private/profile data) to fill in email, phone and
  /// CNIC digits; other users' profiles never include them.
  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc,
      {Map<String, dynamic>? private}) {
    final d = doc.data() ?? {};
    final p = private ?? const <String, dynamic>{};
    return AppUser(
      uid: doc.id,
      name: d['name'] as String? ?? '',
      email: p['email'] as String? ?? d['email'] as String? ?? '',
      phone: p['phone'] as String? ?? d['phone'] as String? ?? '',
      organization: d['organization'] as String? ?? '',
      verified: d['verified'] as bool? ?? false,
      verifiedVia: d['verifiedVia'] as String? ?? '',
      walksCompleted: (d['walksCompleted'] as num?)?.toInt() ?? 0,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      gender: d['gender'] as String? ?? '',
      cnicLast4: p['cnicLast4'] as String? ?? d['cnicLast4'] as String? ?? '',
    );
  }

  bool get hasGender => gender.isNotEmpty;

  String get firstName => name.trim().split(' ').first;

  String get initials => initialsOf(name);

  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}
