import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Small pure helpers for privacy and blocking, shared by the app,
/// the tests and (by the same formulas) firestore.rules.
class Privacy {
  Privacy._();

  /// Document id in user_lookup for an email address or E.164 phone number:
  /// the SHA-256 (lowercase hex) of `email:ADDRESS` or `phone:NUMBER`.
  /// The rules recompute it from the signed-in user's token, so a user can
  /// only register lookups for their own verified email or phone.
  static String lookupKey(String kind, String value) =>
      sha256.convert(utf8.encode('$kind:$value')).toString();

  static String emailKey(String email) => lookupKey('email', email.trim().toLowerCase());

  static String phoneKey(String e164Phone) => lookupKey('phone', e164Phone);

  /// Id of the block document between two users: both uids, sorted, joined
  /// with "_", so A-blocks-B and B-blocks-A use the same document.
  static String pairKey(String a, String b) =>
      a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';
}
