import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../models/trusted_contact.dart';
import '../utils/privacy.dart';
import 'db.dart';

/// User profiles, the trusted circle and the in-app notification inbox.
class UserService {
  UserService._();
  static final instance = UserService._();

  // ---------------------------------------------------------------- Profile

  /// The signed-in user's own profile: the public document merged with
  /// their owner-only private details.
  Stream<AppUser?> profileStream(String uid) {
    late final StreamController<AppUser?> controller;
    StreamSubscription? publicSub, privateSub;
    DocumentSnapshot<Map<String, dynamic>>? publicDoc;
    Map<String, dynamic>? privateData;
    var privateLoaded = false;
    var waitedForServer = false;
    Timer? serverWait;

    void emit() {
      final doc = publicDoc;
      if (doc == null || !privateLoaded) return;
      final user = doc.exists ? AppUser.fromDoc(doc, private: privateData) : null;
      final incomplete = user == null || user.name.trim().isEmpty || !user.hasGender;
      // On app start Firestore first answers from the phone's offline cache,
      // which can be empty or half-written. Treating that as "no profile"
      // wrongly showed the profile (CNIC) setup page, which then jumped to
      // Home when the real profile arrived from the server. So an incomplete
      // profile is only trusted once the server has confirmed it, or after a
      // short wait when there is no internet.
      if (incomplete && doc.metadata.isFromCache && !waitedForServer) return;
      controller.add(user);
    }

    controller = StreamController<AppUser?>(
      onListen: () {
        serverWait = Timer(const Duration(seconds: 8), () {
          waitedForServer = true;
          emit();
        });
        // includeMetadataChanges: also tells us when the server confirms
        // data that was already in the cache.
        publicSub = Db.users.doc(uid).snapshots(includeMetadataChanges: true).listen((d) {
          publicDoc = d;
          emit();
        }, onError: controller.addError);
        privateSub = Db.userPrivate(uid).snapshots().listen((d) {
          privateData = d.data();
          privateLoaded = true;
          emit();
        }, onError: (Object e) {
          debugPrint('Private profile unavailable: $e');
          privateLoaded = true;
          emit();
        });
      },
      onCancel: () async {
        serverWait?.cancel();
        await publicSub?.cancel();
        await privateSub?.cancel();
      },
    );
    return controller.stream;
  }

  /// Another user's public profile (name, verified badge, gender, walks).
  Future<AppUser?> getUser(String uid) async {
    final doc = await Db.users.doc(uid).get();
    return doc.exists ? AppUser.fromDoc(doc) : null;
  }

  static const _privateFields = ['email', 'phone', 'cnicLast4', 'fcmTokens'];

  /// Creates or refreshes the user's documents from their verified Firebase
  /// identity: the public profile, the private details, and the lookup
  /// fingerprints that let friends link them as a trusted contact.
  Future<void> ensureProfile(User user, {String? name}) async {
    final ref = Db.users.doc(user.uid);
    final existing = await ref.get();
    final phoneVerified = user.phoneNumber?.isNotEmpty ?? false;
    final email = (user.email ?? '').toLowerCase();
    final phone = user.phoneNumber ?? '';

    final data = <String, dynamic>{
      'verified': user.emailVerified || phoneVerified,
      'verifiedVia': phoneVerified ? 'phone' : 'email',
    };
    final resolvedName = name ?? user.displayName;
    if (resolvedName != null && resolvedName.isNotEmpty) data['name'] = resolvedName;
    if (!existing.exists) {
      data['createdAt'] = FieldValue.serverTimestamp();
      data['walksCompleted'] = 0;
      data.putIfAbsent('name', () => '');
    }
    // Move details saved by older versions out of the public document.
    final legacy = <String, dynamic>{};
    for (final f in _privateFields) {
      if (existing.data()?.containsKey(f) ?? false) {
        legacy[f] = existing.data()![f];
        data[f] = FieldValue.delete();
      }
    }
    await ref.set(data, SetOptions(merge: true));

    await Db.userPrivate(user.uid).set({
      ...legacy,
      'email': email,
      'phone': phone,
    }, SetOptions(merge: true));

    // Fingerprints only for identities the auth token actually verified.
    try {
      if (email.isNotEmpty && user.emailVerified) {
        await Db.userLookup.doc(Privacy.emailKey(email)).set({'uid': user.uid});
      }
      if (phoneVerified) {
        await Db.userLookup.doc(Privacy.phoneKey(phone)).set({'uid': user.uid});
      }
    } catch (e) {
      debugPrint('Could not save contact lookup: $e');
    }
  }

  Future<void> updateProfile(
    String uid, {
    required String name,
    String? organization,
    String? gender,
    String? cnicLast4,
  }) =>
      Future.wait([
        Db.users.doc(uid).set({
          'name': name.trim(),
          if (organization != null) 'organization': organization.trim(),
          'gender': ?gender,
        }, SetOptions(merge: true)),
        if (cnicLast4 != null)
          Db.userPrivate(uid).set({'cnicLast4': cnicLast4}, SetOptions(merge: true)),
      ]);

  Future<void> addFcmToken(String uid, String token) =>
      Db.userPrivate(uid).set({
        'fcmTokens': FieldValue.arrayUnion([token])
      }, SetOptions(merge: true));

  Future<void> removeFcmToken(String uid, String token) =>
      Db.userPrivate(uid).set({
        'fcmTokens': FieldValue.arrayRemove([token])
      }, SetOptions(merge: true));

  // --------------------------------------------------------- Trusted circle

  Stream<List<TrustedContact>> contactsStream(String uid) => Db.contacts(uid)
      .orderBy('name')
      .snapshots()
      .map((s) => s.docs.map(TrustedContact.fromDoc).toList());

  Future<List<TrustedContact>> getContacts(String uid) async {
    final s = await Db.contacts(uid).get();
    return s.docs.map(TrustedContact.fromDoc).toList();
  }

  /// Saves a contact. If the phone/email belongs to a Night Owl user, the
  /// contact is linked so they get in-app alerts and can watch the live map.
  Future<void> saveContact(String uid, TrustedContact contact) async {
    final phone = contact.phone.isEmpty ? '' : normalizePhone(contact.phone);
    final email = contact.email.trim().toLowerCase();
    final linked = await _findUserId(phone: phone, email: email);
    final data = TrustedContact(
      id: contact.id,
      name: contact.name.trim(),
      phone: phone,
      email: email,
      relation: contact.relation.trim(),
      linkedUid: linked == uid ? null : linked,
    ).toMap();
    if (contact.id.isEmpty) {
      await Db.contacts(uid).add(data);
    } else {
      await Db.contacts(uid).doc(contact.id).set(data);
    }
  }

  Future<void> deleteContact(String uid, String contactId) =>
      Db.contacts(uid).doc(contactId).delete();

  /// Finds a Night Owl user by the fingerprint of their phone or email.
  Future<String?> _findUserId({required String phone, required String email}) async {
    final keys = [
      if (phone.isNotEmpty) Privacy.phoneKey(phone),
      if (email.isNotEmpty) Privacy.emailKey(email),
    ];
    for (final key in keys) {
      try {
        final doc = await Db.userLookup.doc(key).get();
        final uid = doc.data()?['uid'] as String?;
        if (uid != null) return uid;
      } catch (e) {
        debugPrint('Contact lookup failed: $e');
      }
    }
    return null;
  }

  /// Uids of trusted contacts that also use the app.
  Future<List<String>> linkedContactUids(String uid) async {
    final contacts = await getContacts(uid);
    return contacts.map((c) => c.linkedUid).whereType<String>().toSet().toList();
  }

  // ------------------------------------------------------------ Notifications

  Stream<List<AppNotification>> notificationsStream(String uid) => Db.notifications(uid)
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(AppNotification.fromDoc).toList());

  Stream<int> unreadCount(String uid) => Db.notifications(uid)
      .where('read', isEqualTo: false)
      .snapshots()
      .map((s) => s.size);

  Future<void> markRead(String uid, String id) =>
      Db.notifications(uid).doc(id).update({'read': true});

  Future<void> markAllRead(String uid) async {
    final s = await Db.notifications(uid).where('read', isEqualTo: false).get();
    final batch = Db.fs.batch();
    for (final d in s.docs) {
      batch.update(d.reference, {'read': true});
    }
    await batch.commit();
  }

  /// Delivers a notification to another user's inbox (and push, via Cloud Functions).
  Future<void> notify(
    String toUid, {
    required String type,
    required String title,
    required String body,
    required String fromUid,
    String? sessionId,
    String? requestId,
    String? trackId,
  }) =>
      Db.notifications(toUid).add({
        'type': type,
        'title': title,
        'body': body,
        'fromUid': fromUid,
        'sessionId': sessionId,
        'requestId': requestId,
        'trackId': trackId,
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

  Future<void> notifyMany(
    Iterable<String> toUids, {
    required String type,
    required String title,
    required String body,
    required String fromUid,
    String? sessionId,
    String? trackId,
  }) =>
      // One failed recipient (e.g. someone who blocked the sender) must never
      // stop the others, such as family receiving an SOS.
      Future.wait(toUids.toSet().map((uid) => notify(uid,
              type: type,
              title: title,
              body: body,
              fromUid: fromUid,
              sessionId: sessionId,
              trackId: trackId)
          .catchError((Object e) => debugPrint('Notification to $uid not sent: $e'))));
}
