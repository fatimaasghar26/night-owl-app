import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/app_user.dart';
import '../models/walk_session.dart';
import '../utils/privacy.dart';
import 'db.dart';

/// One block between two users, seen from the signed-in user's side.
class BlockEntry {
  final String otherUid;
  final String otherName;
  final bool blockedByMe;
  final DateTime? createdAt;

  const BlockEntry({
    required this.otherUid,
    required this.otherName,
    required this.blockedByMe,
    this.createdAt,
  });
}

/// Reasons offered when reporting a user.
const reportReasons = [
  'Inappropriate or offensive messages',
  'Harassment or threats',
  'Fake profile or impersonation',
  'Did not show up',
  'Unsafe behaviour during the walk',
  'Other',
];

/// Blocking and reporting other users.
///
/// A block is one document per pair (blocks/{uidA_uidB}) and works both
/// ways: neither person sees, matches, messages or notifies the other again.
/// firestore.rules enforce this on the server, so it cannot be bypassed.
class ModerationService {
  ModerationService._();
  static final instance = ModerationService._();

  Stream<List<BlockEntry>> blocksStream(String myUid) => Db.blocks
      .where('members', arrayContains: myUid)
      .snapshots()
      .map((s) => s.docs.map((d) => _entry(myUid, d.data())).toList());

  /// Everyone I must not be matched with: people I blocked and people who blocked me.
  Stream<Set<String>> blockedUidsStream(String myUid) =>
      blocksStream(myUid).map((list) => list.map((b) => b.otherUid).toSet());

  Future<Set<String>> blockedUids(String myUid) async {
    try {
      final s = await Db.blocks.where('members', arrayContains: myUid).get();
      return s.docs.map((d) => _entry(myUid, d.data()).otherUid).toSet();
    } catch (e) {
      debugPrint('Could not load blocks: $e');
      return {};
    }
  }

  BlockEntry _entry(String myUid, Map<String, dynamic> d) {
    final members = List<String>.from(d['members'] as List? ?? const []);
    final blocker = d['blocker'] as String? ?? '';
    return BlockEntry(
      otherUid: members.firstWhere((u) => u != myUid, orElse: () => ''),
      otherName: blocker == myUid ? (d['blockedName'] as String? ?? '') : '',
      blockedByMe: blocker == myUid,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Blocks [otherUid] and cancels any walk the two of you have planned or
  /// in progress, re-opening both walk requests so each can find someone else.
  Future<void> block(AppUser me, {required String otherUid, required String otherName}) async {
    final members = [me.uid, otherUid]..sort();
    await Db.blocks.doc(Privacy.pairKey(me.uid, otherUid)).set({
      'members': members,
      'blocker': me.uid,
      'blockedName': otherName,
      'createdAt': FieldValue.serverTimestamp(),
    });

    final sessions = await Db.sessions.where('participants', arrayContains: me.uid).get();
    for (final doc in sessions.docs) {
      final s = WalkSession.fromDoc(doc);
      if (!s.participants.contains(otherUid)) continue;
      if (!(s.isProposed || s.isMatched || s.isActive)) continue;
      final batch = Db.fs.batch();
      batch.update(doc.reference, {'status': 'cancelled'});
      for (final m in s.members.values) {
        batch.update(Db.walkRequests.doc(m.requestId), {'status': 'open', 'sessionId': null});
      }
      try {
        await batch.commit();
      } catch (e) {
        debugPrint('Could not cancel walk ${s.id} after block: $e');
      }
    }
  }

  /// Removes a block you created. Blocks someone else created can't be undone by you.
  Future<void> unblock(AppUser me, String otherUid) =>
      Db.blocks.doc(Privacy.pairKey(me.uid, otherUid)).delete();

  /// Sends a report for the safety team to review.
  Future<void> report(
    AppUser me, {
    required String reportedUid,
    required String reportedName,
    required String reason,
    String details = '',
    String? sessionId,
  }) =>
      Db.reports.add({
        'reporterUid': me.uid,
        'reporterName': me.name,
        'reportedUid': reportedUid,
        'reportedName': reportedName,
        'reason': reason,
        'details': details.trim(),
        'sessionId': sessionId,
        'status': 'open',
        'createdAt': FieldValue.serverTimestamp(),
      });
}
