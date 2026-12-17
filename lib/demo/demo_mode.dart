import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';

import '../services/auth_service.dart';
import '../services/db.dart';
import '../utils/privacy.dart';

/// Offline demo used when Firebase has not been configured yet.
///
/// Swaps Firestore and Auth for in-memory fakes, seeds realistic sample data
/// around COMSATS Wah Campus, and simulates the other people (chat replies,
/// a walk partner who moves). Any email/password or phone number logs in as
/// the demo user. Nothing is saved: restarting the app resets the demo.
class DemoMode {
  DemoMode._();

  static bool enabled = false;
  static const meUid = 'demo-me';

  static final _fs = FakeFirebaseFirestore();
  static Timer? _partnerTimer;
  static int _replyIndex = 0;

  static Future<void> start() async {
    enabled = true;
    Db.override = _fs;
    AuthService.override = MockFirebaseAuth(
      mockUser: MockUser(
        uid: meUid,
        email: 'saher@students.cuiwah.edu.pk',
        displayName: 'Saher Irfan',
        isEmailVerified: true,
      ),
    );
    await _seed();
    _partnerTimer = Timer.periodic(const Duration(seconds: 4), (_) => _movePartners());
  }

  // ------------------------------------------------------------------ Places

  static Map<String, dynamic> _p(double lat, double lng, String address) =>
      {'lat': lat, 'lng': lng, 'address': address};

  static final _campus = _p(33.7463, 72.7867, 'COMSATS University, Wah Campus');
  static final _campusGate = _p(33.7471, 72.7879, 'COMSATS Main Gate, G.T. Road');
  static final _library = _p(33.7458, 72.7858, 'COMSATS Library, Wah Cantt');
  static final _lalarukh = _p(33.7598, 72.7702, 'Lalarukh Colony, Wah Cantt');
  static final _lalarukhMarket = _p(33.7609, 72.7690, 'Lalarukh Market, Wah Cantt');
  static final _pofHospital = _p(33.7712, 72.7311, 'POF Hospital, Wah Cantt');
  static final _hostel = _p(33.7437, 72.7841, 'Girls Hostel, Wah Cantt');

  // -------------------------------------------------------------------- Seed

  static Future<void> _seed() async {
    final now = DateTime.now();
    Timestamp at(Duration d) => Timestamp.fromDate(now.add(d));
    final users = Db.users;

    // Same layout as the real app: public profile, owner-only private
    // details, and lookup fingerprints for linking trusted contacts.
    Future<void> user(String uid, String name, String email, String phone, int walks,
        {String gender = 'female', String cnicLast4 = '4562'}) async {
      await users.doc(uid).set({
        'name': name,
        'gender': gender,
        'organization': 'COMSATS University, Wah Campus',
        'verified': true,
        'verifiedVia': 'email',
        'walksCompleted': walks,
        'createdAt': at(const Duration(days: -40)),
      });
      await Db.userPrivate(uid).set({'email': email, 'phone': phone, 'cnicLast4': cnicLast4});
      await Db.userLookup.doc(Privacy.emailKey(email)).set({'uid': uid});
      await Db.userLookup.doc(Privacy.phoneKey(phone)).set({'uid': uid});
    }

    await user(meUid, 'Saher Irfan', 'saher@students.cuiwah.edu.pk', '+923001112233', 7);
    await user('u-fatima', 'Fatima Asgher', 'fatima@students.cuiwah.edu.pk', '+923004445566', 11);
    await user('u-ayesha', 'Ayesha Khan', 'ayesha@students.cuiwah.edu.pk', '+923007778899', 4);
    await user('u-hina', 'Hina Malik', 'hina@students.cuiwah.edu.pk', '+923211234567', 9);
    await user('u-zara', 'Zara Ahmed', 'zara@students.cuiwah.edu.pk', '+923331234567', 2);
    // A male student on the same route: never shown to the women above.
    await user('u-ali', 'Ali Raza', 'ali@students.cuiwah.edu.pk', '+923451234567', 5,
        gender: 'male', cnicLast4: '7731');

    // Trusted circle.
    final contacts = Db.contacts(meUid);
    await contacts.add({
      'name': 'Ammi',
      'phone': '+923005556677',
      'email': '',
      'relation': 'Parent',
      'linkedUid': null,
    });
    await contacts.add({
      'name': 'Fatima Asgher',
      'phone': '+923004445566',
      'email': 'fatima@students.cuiwah.edu.pk',
      'relation': 'Friend',
      'linkedUid': 'u-fatima',
    });
    await contacts.add({
      'name': 'Ali Irfan',
      'phone': '+923119998877',
      'email': '',
      'relation': 'Sibling',
      'linkedUid': null,
    });

    // Open walk requests around campus, departing soon.
    Future<void> request(String id, String uid, String name, Map<String, dynamic> start,
            Map<String, dynamic> dest, int minutes, {String gender = 'female'}) =>
        Db.walkRequests.doc(id).set({
          'uid': uid,
          'userName': name,
          'gender': gender,
          'start': start,
          'destination': dest,
          'departAt': at(Duration(minutes: minutes)),
          'status': 'open',
          'sessionId': null,
          'createdAt': at(const Duration(minutes: -10)),
        });

    await request('req-me', meUid, 'Saher Irfan', _campus, _lalarukh, 10);
    await request('req-ayesha', 'u-ayesha', 'Ayesha Khan', _campusGate, _lalarukhMarket, 15);
    await request('req-hina', 'u-hina', 'Hina Malik', _library, _lalarukh, 5);
    await request('req-zara', 'u-zara', 'Zara Ahmed', _campus, _pofHospital, 20);
    await request('req-ali', 'u-ali', 'Ali Raza', _campusGate, _lalarukh, 8, gender: 'male');

    Map<String, dynamic> member(String name, String requestId, Map<String, dynamic> start,
            Map<String, dynamic> dest, {bool arrived = false}) =>
        {
          'name': name,
          'requestId': requestId,
          'start': start,
          'destination': dest,
          'arrived': arrived,
        };

    // Hina has asked Saher to walk together (incoming request on Home).
    await Db.sessions.doc('req-hina_req-me').set({
      'participants': ['u-hina', meUid],
      'status': 'proposed',
      'proposedBy': 'u-hina',
      'departAt': at(const Duration(minutes: 5)),
      'createdAt': at(const Duration(minutes: -3)),
      'members': {
        'u-hina': member('Hina Malik', 'req-hina', _library, _lalarukh),
        meUid: member('Saher Irfan', 'req-me', _campus, _lalarukh),
      },
    });

    // History: two completed walks with chat.
    Future<void> pastWalk(String id, String uid, String name, int daysAgo, List<List<String>> chat) async {
      final when = now.subtract(Duration(days: daysAgo, hours: 2));
      await Db.sessions.doc(id).set({
        'participants': [meUid, uid],
        'status': 'completed',
        'proposedBy': meUid,
        'departAt': Timestamp.fromDate(when),
        'createdAt': Timestamp.fromDate(when),
        'startedAt': Timestamp.fromDate(when.add(const Duration(minutes: 8))),
        'completedAt': Timestamp.fromDate(when.add(const Duration(minutes: 31))),
        'members': {
          meUid: member('Saher Irfan', 'old-$id-me', _campus, _lalarukh, arrived: true),
          uid: member(name, 'old-$id-them', _campusGate, _lalarukhMarket, arrived: true),
        },
      });
      for (var i = 0; i < chat.length; i++) {
        await Db.messages(id).add({
          'senderId': chat[i][0] == 'me' ? meUid : uid,
          'senderName': chat[i][0] == 'me' ? 'Saher Irfan' : name,
          'text': chat[i][1],
          'createdAt': Timestamp.fromDate(when.add(Duration(minutes: i))),
        });
      }
    }

    await pastWalk('past-fatima', 'u-fatima', 'Fatima Asgher', 2, [
      ['them', 'Hi! Leaving the library in 5 min'],
      ['me', "I'm at the main gate"],
      ['them', 'I can see you'],
      ['me', 'Great, let\'s go'],
    ]);
    await pastWalk('past-ayesha', 'u-ayesha', 'Ayesha Khan', 6, [
      ['me', 'On my way'],
      ['them', "Let's meet at the bus stop"],
    ]);

    // Fatima is walking right now and shared her live location with Saher.
    await Db.liveTracks.doc('track-fatima').set({
      'ownerUid': 'u-fatima',
      'ownerName': 'Fatima Asgher',
      'ownerPhone': '+923004445566',
      'partnerName': 'Zara Ahmed',
      'sessionId': null,
      'status': 'walking',
      'start': _campus,
      'destination': _hostel,
      'location': _p(33.7452, 72.7853, ''),
      'expectedArrivalAt': at(const Duration(minutes: 12)),
      'startedAt': at(const Duration(minutes: -6)),
      'updatedAt': at(Duration.zero),
    });

    // Inbox.
    Future<void> notify(String type, String title, String body, int minutesAgo, bool read,
            {String? sessionId, String? requestId, String? trackId, String from = 'u-hina'}) =>
        Db.notifications(meUid).add({
          'type': type,
          'title': title,
          'body': body,
          'fromUid': from,
          'sessionId': sessionId,
          'requestId': requestId,
          'trackId': trackId,
          'read': read,
          'createdAt': at(Duration(minutes: -minutesAgo)),
        });

    await notify('match_request', 'Hina wants to walk with you',
        'Heading to Lalarukh Colony, Wah Cantt. Tap to accept.', 3, false,
        sessionId: 'req-hina_req-me');
    await notify('match_found', 'New walk buddy nearby',
        'Ayesha is heading towards Lalarukh Market around 9:15 PM.', 8, false,
        requestId: 'req-me', from: 'u-ayesha');
    await notify('walk_started', 'Fatima started a walk',
        'Walking with Zara Ahmed to Girls Hostel. Tap to watch live.', 6, true,
        trackId: 'track-fatima', from: 'u-fatima');
    await notify('arrived', 'Fatima arrived safely', 'Fatima reached Lalarukh Market.', 2880, true,
        trackId: 'track-fatima', from: 'u-fatima');
  }

  // -------------------------------------------------------------- Simulation

  static const _replies = [
    'Sounds good!',
    "I'm near the library, coming to the gate",
    'Wearing a blue scarf so you can spot me',
    'Almost there',
  ];

  /// The demo partner answers chat messages after a short pause.
  static void replyToChat(String sessionId, String partnerUid, String partnerName) {
    Future.delayed(const Duration(seconds: 2), () {
      Db.messages(sessionId).add({
        'senderId': partnerUid,
        'senderName': partnerName,
        'text': _replies[_replyIndex++ % _replies.length],
        'createdAt': Timestamp.now(),
      });
    });
  }

  /// Walk partners in active demo walks move towards their destination.
  static Future<void> _movePartners() async {
    final active = await Db.sessions.where('status', isEqualTo: 'active').get();
    for (final doc in active.docs) {
      final members = Map<String, dynamic>.from(doc.data()['members'] as Map);
      for (final entry in members.entries) {
        if (entry.key == meUid) continue;
        final m = Map<String, dynamic>.from(entry.value as Map);
        if (m['arrived'] == true) continue;
        final dest = Map<String, dynamic>.from(m['destination'] as Map);
        final from = Map<String, dynamic>.from((m['location'] ?? m['start']) as Map);
        double step(String k) =>
            (from[k] as num).toDouble() + ((dest[k] as num) - (from[k] as num)) * 0.05;
        await doc.reference.update({
          'members.${entry.key}.location': {'lat': step('lat'), 'lng': step('lng'), 'address': ''},
          'members.${entry.key}.locationUpdatedAt': Timestamp.now(),
        });
      }
    }
  }

  static void stop() => _partnerTimer?.cancel();
}
