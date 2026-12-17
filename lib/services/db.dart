import 'package:cloud_firestore/cloud_firestore.dart';

/// Central place for Firestore collection references.
class Db {
  Db._();

  /// Set by demo mode to an in-memory Firestore.
  static FirebaseFirestore? override;

  static FirebaseFirestore get fs => override ?? FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> get users => fs.collection('users');

  static CollectionReference<Map<String, dynamic>> contacts(String uid) =>
      users.doc(uid).collection('contacts');

  static CollectionReference<Map<String, dynamic>> notifications(String uid) =>
      users.doc(uid).collection('notifications');

  static CollectionReference<Map<String, dynamic>> get walkRequests =>
      fs.collection('walk_requests');

  static CollectionReference<Map<String, dynamic>> get sessions =>
      fs.collection('walk_sessions');

  static CollectionReference<Map<String, dynamic>> messages(String sessionId) =>
      sessions.doc(sessionId).collection('messages');

  /// Publicly readable (by id) live-location documents for trusted contacts.
  static CollectionReference<Map<String, dynamic>> get liveTracks =>
      fs.collection('live_tracks');

  static CollectionReference<Map<String, dynamic>> get alerts => fs.collection('alerts');

  /// Owner-only details (email, phone, CNIC digits, push tokens).
  /// Other users can read only the public users/{uid} document.
  static DocumentReference<Map<String, dynamic>> userPrivate(String uid) =>
      users.doc(uid).collection('private').doc('profile');

  /// user_lookup/{sha256 of "email:…" or "phone:…"} → { uid }.
  /// Lets the app link a trusted contact who also uses Night Owl without
  /// anyone being able to browse other users' emails or phone numbers.
  static CollectionReference<Map<String, dynamic>> get userLookup =>
      fs.collection('user_lookup');

  /// blocks/{uidA_uidB} — one document per blocked pair (see pairKey).
  static CollectionReference<Map<String, dynamic>> get blocks => fs.collection('blocks');

  /// reports/{id} — users reporting other users, reviewed by the team.
  static CollectionReference<Map<String, dynamic>> get reports => fs.collection('reports');
}

/// Normalises Pakistani phone numbers to E.164, e.g. 0300-1234567 -> +923001234567.
String normalizePhone(String input) {
  var p = input.replaceAll(RegExp(r'[^\d+]'), '');
  if (p.isEmpty) return '';
  if (p.startsWith('00')) p = '+${p.substring(2)}';
  if (p.startsWith('0')) p = '+92${p.substring(1)}';
  if (p.startsWith('92') && !p.startsWith('+')) p = '+$p';
  if (!p.startsWith('+')) p = '+92$p';
  return p;
}
