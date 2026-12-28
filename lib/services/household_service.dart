import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/household.dart';

/// What the app knows about the signed-in user's household.
class HouseholdState {
  const HouseholdState(this.household, {this.loading = false});

  final Household? household;
  final bool loading;
}

class InvalidInviteCode implements Exception {}

/// All Firestore access. Each household is a single document, and every change
/// runs in a transaction so two phones editing at once cannot overwrite
/// each other.
class HouseholdService {
  HouseholdService([FirebaseFirestore? firestore])
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static final _random = Random.secure();

  CollectionReference<Map<String, dynamic>> get _households =>
      _db.collection('households');
  CollectionReference<Map<String, dynamic>> get _codes =>
      _db.collection('inviteCodes');

  String newId() => _households.doc().id;

  /// Eight characters, leaving out look-alikes such as 0/O and 1/I.
  static String newInviteCode() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(
      8,
      (_) => alphabet[_random.nextInt(alphabet.length)],
    ).join();
  }

  Stream<HouseholdState> watch(String uid) => _households
      .where('memberUids', arrayContains: uid)
      .limit(1)
      .snapshots(includeMetadataChanges: true)
      .map((snap) {
        if (snap.docs.isEmpty) {
          // An empty cache does not mean the user has no household.
          return HouseholdState(null, loading: snap.metadata.isFromCache);
        }
        final doc = snap.docs.first;
        return HouseholdState(Household.fromMap(doc.id, doc.data()));
      });

  Future<void> create({
    required String uid,
    required String householdName,
    required String memberName,
  }) async {
    final ref = _households.doc();
    final household = Household.create(
      id: ref.id,
      name: householdName,
      inviteCode: newInviteCode(),
      uid: uid,
      memberName: memberName,
      today: DateTime.now(),
    );
    final batch = _db.batch()
      ..set(ref, household.toMap())
      ..set(_codes.doc(household.inviteCode), {'householdId': ref.id});
    await batch.commit();
  }

  /// Joining takes two writes: the security rules only let an outsider add
  /// themselves, and once in, the rotation can be read and updated.
  Future<void> join({
    required String uid,
    required String code,
    required String memberName,
  }) async {
    final normalized = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{8}$').hasMatch(normalized)) {
      throw InvalidInviteCode();
    }
    final invite = await _codes.doc(normalized).get();
    final householdId = invite.data()?['householdId'] as String?;
    if (householdId == null) throw InvalidInviteCode();

    await _households.doc(householdId).update({
      'memberUids': FieldValue.arrayUnion([uid]),
      'members': FieldValue.arrayUnion([
        Member(id: uid, name: memberName, uid: uid).toMap(),
      ]),
      'joinProof': {'uid': uid, 'code': normalized},
    });
    await admit(householdId, uid);
  }

  Future<void> admit(String householdId, String uid) =>
      update(householdId, (h) => h.admit(uid, DateTime.now()));

  /// Applies [change] to the latest copy of the household.
  Future<void> update(
    String householdId,
    Household Function(Household) change,
  ) {
    final ref = _households.doc(householdId);
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data();
      if (data == null) return;
      final next = change(Household.fromMap(snap.id, data));
      tx.update(ref, next.toMap());
    });
  }

  /// Removes [memberId]. When that is someone else with an account, the invite
  /// code is replaced so they cannot use it to come back. When the last account
  /// leaves, the household is deleted.
  Future<void> removeMember(
    String householdId,
    String memberId, {
    required String byUid,
  }) {
    final ref = _households.doc(householdId);
    final newCode = newInviteCode();
    return _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      final data = snap.data();
      if (data == null) return;
      final before = Household.fromMap(snap.id, data);
      final leaving = before.memberById(memberId);
      if (leaving == null) return;

      var after = before.removeMember(memberId, DateTime.now());
      if (after.memberUids.isEmpty) {
        tx.delete(_codes.doc(before.inviteCode));
        tx.delete(ref);
        return;
      }
      if (leaving.uid != null && leaving.uid != byUid) {
        after = after.withInviteCode(newCode);
        tx.delete(_codes.doc(before.inviteCode));
        tx.set(_codes.doc(newCode), {'householdId': ref.id});
      }
      tx.update(ref, after.toMap());
    });
  }
}
