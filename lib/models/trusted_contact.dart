import 'package:cloud_firestore/cloud_firestore.dart';

/// A member of the user's trusted circle (users/{uid}/contacts/{id}).
/// If the contact also uses Night Owl, [linkedUid] is set and they receive
/// in-app/push alerts and can watch the live map in addition to SMS.
class TrustedContact {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String relation;
  final String? linkedUid;

  const TrustedContact({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.relation = '',
    this.linkedUid,
  });

  factory TrustedContact.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? {};
    return TrustedContact(
      id: doc.id,
      name: d['name'] as String? ?? '',
      phone: d['phone'] as String? ?? '',
      email: d['email'] as String? ?? '',
      relation: d['relation'] as String? ?? '',
      linkedUid: d['linkedUid'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'email': email,
        'relation': relation,
        'linkedUid': linkedUid,
      };
}
