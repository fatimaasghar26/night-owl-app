import 'package:flutter_test/flutter_test.dart';
import 'package:night_owl/models/place_point.dart';
import 'package:night_owl/models/walk_request.dart';
import 'package:night_owl/services/db.dart';
import 'package:night_owl/utils/cnic.dart';
import 'package:night_owl/utils/geo.dart';
import 'package:night_owl/utils/matcher.dart';
import 'package:night_owl/utils/privacy.dart';

// COMSATS Wah campus gate and a few points around Wah Cantt.
const campus = PlacePoint(lat: 33.7463, lng: 72.7867);
const nearCampus = PlacePoint(lat: 33.7480, lng: 72.7880); // ~230 m away
const home = PlacePoint(lat: 33.7700, lng: 72.7500);
const nearHome = PlacePoint(lat: 33.7710, lng: 72.7515); // ~180 m away
const farAway = PlacePoint(lat: 33.6844, lng: 73.0479); // Islamabad

final now = DateTime(2026, 10, 10, 21, 0);

WalkRequest req(String uid, PlacePoint start, PlacePoint dest,
        {int minutes = 0, String status = 'open', String gender = 'female'}) =>
    WalkRequest(
      id: 'req_$uid',
      uid: uid,
      userName: 'User $uid',
      gender: gender,
      start: start,
      destination: dest,
      departAt: now.add(Duration(minutes: minutes)),
      status: status,
    );

void main() {
  group('Geo', () {
    test('haversine distance is accurate', () {
      // Wah campus → Islamabad (Zero Point) is roughly 25 km in a straight line.
      final d = campus.distanceTo(farAway);
      expect(d, inInclusiveRange(24500, 25800));
      expect(campus.distanceTo(campus), 0);
    });

    test('formats distance and walking time', () {
      expect(Geo.formatDistance(420), '420 m');
      expect(Geo.formatDistance(2500), '2.5 km');
      expect(Geo.walkingTime(1300).inMinutes, 16); // 1.3 m/s
      expect(Geo.formatDuration(const Duration(minutes: 75)), '1 h 15 min');
    });
  });

  group('rankMatches', () {
    final mine = req('me', campus, home);

    test('matches a nearby walker going the same way at the same time', () {
      final result = rankMatches(mine, [req('a', nearCampus, nearHome, minutes: 5)]);
      expect(result, hasLength(1));
      expect(result.first.request.uid, 'a');
      expect(result.first.minutesApart, 5);
      expect(result.first.score, greaterThan(70));
    });

    test('excludes own request, closed requests, far starts/destinations and other times', () {
      final result = rankMatches(mine, [
        req('me', campus, home), // myself
        req('closed', campus, home, status: 'matched'),
        req('farStart', farAway, home),
        req('farDest', campus, farAway),
        req('late', campus, home, minutes: 45),
      ]);
      expect(result, isEmpty);
    });

    test('only matches walkers of the same gender', () {
      final result = rankMatches(mine, [
        req('woman', nearCampus, nearHome),
        req('man', campus, home, gender: 'male'),
      ]);
      expect(result.map((c) => c.request.uid), ['woman']);

      final man = req('me2', campus, home, gender: 'male');
      final forMan = rankMatches(man, [
        req('woman', nearCampus, nearHome),
        req('man', campus, home, gender: 'male'),
      ]);
      expect(forMan.map((c) => c.request.uid), ['man']);
    });

    test('never matches a request without a gender', () {
      expect(rankMatches(mine, [req('unknown', campus, home, gender: '')]), isEmpty);
      expect(rankMatches(req('me3', campus, home, gender: ''), [req('a', campus, home)]), isEmpty);
    });

    test('sorts the closest, most punctual match first', () {
      final result = rankMatches(mine, [
        req('ok', nearCampus, nearHome, minutes: 25),
        req('best', campus, home, minutes: 0),
      ]);
      expect(result.map((c) => c.request.uid), ['best', 'ok']);
      expect(result.first.score, 100);
    });
  });

  group('Cnic', () {
    test('validates format', () {
      expect(Cnic.validate('37405-1234567-2'), isNull);
      expect(Cnic.validate('3740512345672'), isNull);
      expect(Cnic.validate('37405-123456'), isNotNull); // too short
      expect(Cnic.validate('97405-1234567-2'), isNotNull); // bad region code
      expect(Cnic.validate('11111-1111111-1'), isNotNull); // all identical
      expect(Cnic.validate(''), isNotNull);
    });

    test('reads gender from the last digit (odd = male, even = female)', () {
      expect(Cnic.genderOf('37405-1234567-2'), Cnic.female);
      expect(Cnic.genderOf('37405-1234567-8'), Cnic.female);
      expect(Cnic.genderOf('37405-1234567-1'), Cnic.male);
      expect(Cnic.genderOf('37405-1234567-9'), Cnic.male);
      expect(Cnic.genderOf('123'), isNull);
    });

    test('formats and masks', () {
      expect(Cnic.format('3740512345672'), '37405-1234567-2');
      expect(Cnic.last4('37405-1234567-2'), '5672');
      expect(Cnic.masked('5672'), '•••••-••••567-2');
    });
  });

  group('Privacy', () {
    test('block key is the same whoever blocks whom', () {
      expect(Privacy.pairKey('uidA', 'uidB'), 'uidA_uidB');
      expect(Privacy.pairKey('uidB', 'uidA'), 'uidA_uidB');
    });

    test('lookup fingerprints are SHA-256 hex and normalise emails', () {
      // sha256("email:saher@students.cuiwah.edu.pk"), same formula as firestore.rules
      final k = Privacy.emailKey('  Saher@Students.CUIWAH.edu.pk ');
      expect(k, Privacy.lookupKey('email', 'saher@students.cuiwah.edu.pk'));
      expect(k, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(Privacy.phoneKey('+923001234567'), isNot(k));
      // Independently computed SHA-256 (Python hashlib) of "email:test@example.com".
      expect(Privacy.emailKey('test@example.com'),
          '06615e725a325cc3ebc3db686430d14f0eef6d7bb5b60eef61db20d84c2c39f0');
    });
  });

  group('normalizePhone', () {
    test('converts local Pakistani numbers to E.164', () {
      expect(normalizePhone('0300-1234567'), '+923001234567');
      expect(normalizePhone('+92 300 1234567'), '+923001234567');
      expect(normalizePhone('923001234567'), '+923001234567');
      expect(normalizePhone('0092 300 1234567'), '+923001234567');
    });
  });
}
