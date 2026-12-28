/// Household data and rotation rules.
///
/// Plain Dart with no Flutter or Firebase imports, so it can be unit tested.
/// Every change returns a new [Household]; nothing is mutated in place.
///
/// Time is split into numbered "cycles" (days, weeks, fortnights or months)
/// counted from [Household.anchorDate]. Who has a chore is calculated from the
/// cycle number, so rotation needs no server or background job.
library;

import 'dart:math';

enum Frequency {
  daily('Every day', 'today'),
  weekly('Every week', 'this week'),
  biweekly('Every 2 weeks', 'these 2 weeks'),
  monthly('Every month', 'this month');

  const Frequency(this.label, this.currentPhrase);

  final String label;
  final String currentPhrase;

  bool get usesWeekday => this == weekly || this == biweekly;
}

/// Calendar dates are held as UTC midnight so daylight saving never shifts them.
DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

String isoDate(DateTime d) => d.toIso8601String().substring(0, 10);

DateTime parseIsoDate(String s) => dateOnly(DateTime.parse(s));

/// The date the first cycle starts when a schedule is chosen on [today].
DateTime anchorFor(
  Frequency f,
  DateTime today, {
  int weekday = DateTime.monday,
}) {
  final d = dateOnly(today);
  return switch (f) {
    Frequency.daily => d,
    Frequency.weekly ||
    Frequency.biweekly => d.subtract(Duration(days: (d.weekday - weekday) % 7)),
    Frequency.monthly => DateTime.utc(d.year, d.month),
  };
}

class Member {
  const Member({required this.id, required this.name, this.uid});

  final String id;
  final String name;

  /// Firebase account, or null for someone added by name only.
  final String? uid;

  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'uid': uid};

  factory Member.fromMap(Map<String, dynamic> m) => Member(
    id: m['id'] as String,
    name: m['name'] as String,
    uid: m['uid'] as String?,
  );
}

class Chore {
  const Chore({
    required this.id,
    required this.title,
    required this.anchorMemberId,
    required this.anchorCycle,
    this.doneCycle,
  });

  final String id;
  final String title;

  /// [anchorMemberId] has this chore during cycle [anchorCycle].
  final String anchorMemberId;
  final int anchorCycle;

  /// Start date of the cycle in which the chore was last ticked off.
  final String? doneCycle;

  Chore copyWith({
    String? title,
    String? anchorMemberId,
    int? anchorCycle,
    String? Function()? doneCycle,
  }) => Chore(
    id: id,
    title: title ?? this.title,
    anchorMemberId: anchorMemberId ?? this.anchorMemberId,
    anchorCycle: anchorCycle ?? this.anchorCycle,
    doneCycle: doneCycle != null ? doneCycle() : this.doneCycle,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'anchorMemberId': anchorMemberId,
    'anchorCycle': anchorCycle,
    'doneCycle': doneCycle,
  };

  factory Chore.fromMap(Map<String, dynamic> m) => Chore(
    id: m['id'] as String,
    title: m['title'] as String,
    anchorMemberId: m['anchorMemberId'] as String,
    anchorCycle: (m['anchorCycle'] as num).toInt(),
    doneCycle: m['doneCycle'] as String?,
  );
}

/// A household-wide deadline: anyone whose chore is still unticked then gets
/// reminded. Only the day field that matches the rotation schedule is used, so
/// changing the schedule never loses the choice.
class ReminderRule {
  const ReminderRule({
    required this.id,
    required this.hour,
    required this.minute,
    this.weekday = DateTime.sunday,
    this.monthDay = 28,
  });

  final String id;
  final int hour;
  final int minute;

  /// Used by weekly and 2-weekly rotations.
  final int weekday;

  /// Used by monthly rotations. At most 28, so every month has it.
  final int monthDay;

  Map<String, dynamic> toMap() => {
    'id': id,
    'hour': hour,
    'minute': minute,
    'weekday': weekday,
    'monthDay': monthDay,
  };

  factory ReminderRule.fromMap(Map<String, dynamic> m) => ReminderRule(
    id: m['id'] as String,
    hour: (m['hour'] as num).toInt(),
    minute: (m['minute'] as num).toInt(),
    weekday: (m['weekday'] as num).toInt(),
    monthDay: (m['monthDay'] as num).toInt(),
  );
}

class Household {
  const Household({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.memberUids,
    required this.members,
    required this.rotation,
    required this.frequency,
    required this.anchorDate,
    this.chores = const [],
    this.reminders = const [],
  });

  final String id;
  final String name;
  final String inviteCode;

  /// Accounts allowed to read and edit this household.
  final List<String> memberUids;
  final List<Member> members;

  /// Member ids in the order chores are handed on.
  final List<String> rotation;
  final Frequency frequency;
  final DateTime anchorDate;
  final List<Chore> chores;
  final List<ReminderRule> reminders;

  factory Household.create({
    required String id,
    required String name,
    required String inviteCode,
    required String uid,
    required String memberName,
    required DateTime today,
  }) => Household(
    id: id,
    name: name,
    inviteCode: inviteCode,
    memberUids: [uid],
    members: [Member(id: uid, name: memberName, uid: uid)],
    rotation: [uid],
    frequency: Frequency.weekly,
    anchorDate: anchorFor(Frequency.weekly, today),
  );

  // ---- Schedule ----

  int cycleAt(DateTime date) {
    final d = dateOnly(date);
    if (frequency == Frequency.monthly) {
      return (d.year - anchorDate.year) * 12 + d.month - anchorDate.month;
    }
    final length = switch (frequency) {
      Frequency.daily => 1,
      Frequency.weekly => 7,
      _ => 14,
    };
    return (d.difference(anchorDate).inDays / length).floor();
  }

  DateTime cycleStart(int cycle) => switch (frequency) {
    Frequency.daily => anchorDate.add(Duration(days: cycle)),
    Frequency.weekly => anchorDate.add(Duration(days: 7 * cycle)),
    Frequency.biweekly => anchorDate.add(Duration(days: 14 * cycle)),
    Frequency.monthly => DateTime.utc(
      anchorDate.year,
      anchorDate.month + cycle,
    ),
  };

  // ---- Queries ----

  Member? memberById(String id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  Member? memberForUid(String uid) {
    for (final m in members) {
      if (m.uid == uid) return m;
    }
    return null;
  }

  /// Member id responsible for [chore] during [cycle].
  String assigneeId(Chore chore, int cycle) {
    if (rotation.isEmpty) return chore.anchorMemberId;
    final start = max(0, rotation.indexOf(chore.anchorMemberId));
    // Dart's % is never negative for a positive divisor.
    return rotation[(start + cycle - chore.anchorCycle) % rotation.length];
  }

  bool isDone(Chore chore, DateTime today) =>
      chore.doneCycle == isoDate(cycleStart(cycleAt(today)));

  /// The day [rule] falls on within [cycle]. In a 2-week rotation this is the
  /// second week, just before chores change hands.
  DateTime deadline(ReminderRule rule, int cycle) {
    final start = cycleStart(cycle);
    final offset = switch (frequency) {
      Frequency.daily => 0,
      Frequency.weekly => (rule.weekday - start.weekday) % 7,
      Frequency.biweekly => 7 + (rule.weekday - start.weekday) % 7,
      Frequency.monthly => rule.monthDay - 1,
    };
    return start.add(Duration(days: offset));
  }

  // ---- Chores ----

  Household addChore(String id, String title, DateTime today) {
    if (rotation.isEmpty) return this;
    final cycle = cycleAt(today);
    return _copy(
      chores: [
        ...chores,
        Chore(
          id: id,
          title: title,
          anchorMemberId: _leastLoaded(chores, cycle, rotation),
          anchorCycle: cycle,
        ),
      ],
    );
  }

  Household renameChore(String choreId, String title) =>
      _mapChore(choreId, (c) => c.copyWith(title: title));

  Household removeChore(String choreId, DateTime today) => _copy(
    chores: chores.where((c) => c.id != choreId).toList(),
  )._balanced(today);

  /// Hands a chore to someone else; rotation carries on from them.
  Household assignChore(String choreId, String memberId, DateTime today) {
    if (!rotation.contains(memberId)) return this;
    return _mapChore(
      choreId,
      (c) => c.copyWith(anchorMemberId: memberId, anchorCycle: cycleAt(today)),
    );
  }

  Household setDone(String choreId, bool done, DateTime today) {
    final key = isoDate(cycleStart(cycleAt(today)));
    return _mapChore(
      choreId,
      (c) => c.copyWith(doneCycle: () => done ? key : null),
    );
  }

  /// Changes how often chores rotate. Nobody's current chores change.
  Household setSchedule(
    Frequency next,
    DateTime today, {
    int weekday = DateTime.monday,
  }) {
    final cycle = cycleAt(today);
    final anchor = anchorFor(next, today, weekday: weekday);
    final updated = _copy(frequency: next, anchorDate: anchor);
    final newCycle = updated.cycleAt(today);
    final newKey = isoDate(updated.cycleStart(newCycle));
    return updated._copy(
      chores: [
        for (final c in chores)
          c.copyWith(
            anchorMemberId: assigneeId(c, cycle),
            anchorCycle: newCycle,
            doneCycle: () => isDone(c, today) ? newKey : null,
          ),
      ],
    );
  }

  // ---- Members ----

  /// Adds someone who does not have the app.
  Household addMember(String id, String name, DateTime today) {
    final rebased = _rebased(today);
    return rebased
        ._copy(
          members: [
            ...members,
            Member(id: id, name: name),
          ],
          rotation: [...rotation, id],
        )
        ._balanced(today);
  }

  /// Puts a newly joined account into the rotation. If someone was already
  /// added by the same name without an account, the newcomer takes their place.
  Household admit(String uid, DateTime today) {
    final joined = memberById(uid);
    if (joined == null || rotation.contains(uid)) return this;

    final wanted = joined.name.trim().toLowerCase();
    Member? placeholder;
    for (final m in members) {
      if (m.uid == null && m.name.trim().toLowerCase() == wanted) {
        placeholder = m;
        break;
      }
    }

    final rebased = _rebased(today);
    if (placeholder != null) {
      final oldId = placeholder.id;
      return rebased._copy(
        members: members.where((m) => m.id != oldId).toList(),
        rotation: [for (final id in rotation) id == oldId ? uid : id],
        chores: [
          for (final c in rebased.chores)
            c.anchorMemberId == oldId ? c.copyWith(anchorMemberId: uid) : c,
        ],
      );
    }
    return rebased._copy(rotation: [...rotation, uid])._balanced(today);
  }

  /// Removes a member and shares their chores among everyone left.
  Household removeMember(String memberId, DateTime today) {
    final leaving = memberById(memberId);
    if (leaving == null) return this;
    final cycle = cycleAt(today);
    final remaining = rotation.where((id) => id != memberId).toList();

    final rebased = _rebased(today).chores;
    final kept = rebased.where((c) => c.anchorMemberId != memberId).toList();
    final shared = <String, Chore>{for (final c in kept) c.id: c};
    for (final c in rebased.where((c) => c.anchorMemberId == memberId)) {
      if (remaining.isEmpty) {
        shared[c.id] = c;
        continue;
      }
      final next = c.copyWith(
        anchorMemberId: _leastLoaded(shared.values, cycle, remaining),
      );
      shared[c.id] = next;
    }

    return _copy(
      memberUids: memberUids.where((u) => u != leaving.uid).toList(),
      members: members.where((m) => m.id != memberId).toList(),
      rotation: remaining,
      chores: [for (final c in rebased) shared[c.id]!],
    )._balanced(today);
  }

  Household withInviteCode(String code) => _copy(inviteCode: code);

  // ---- Reminders ----

  /// Adds [rule], or replaces the one with the same id.
  Household saveReminder(ReminderRule rule) => _copy(
    reminders: [
      for (final r in reminders)
        if (r.id != rule.id) r,
      rule,
    ],
  );

  Household removeReminder(String id) =>
      _copy(reminders: reminders.where((r) => r.id != id).toList());

  // ---- Serialisation ----

  Map<String, dynamic> toMap() => {
    'name': name,
    'inviteCode': inviteCode,
    'memberUids': memberUids,
    'members': [for (final m in members) m.toMap()],
    'rotation': rotation,
    'frequency': frequency.name,
    'anchorDate': isoDate(anchorDate),
    'chores': [for (final c in chores) c.toMap()],
    'reminders': [for (final r in reminders) r.toMap()],
  };

  factory Household.fromMap(String id, Map<String, dynamic> m) {
    List<Map<String, dynamic>> maps(String key) => [
      for (final e in (m[key] as List? ?? const []))
        Map<String, dynamic>.from(e as Map),
    ];
    return Household(
      id: id,
      name: m['name'] as String,
      inviteCode: m['inviteCode'] as String,
      memberUids: List<String>.from(m['memberUids'] as List),
      members: maps('members').map(Member.fromMap).toList(),
      rotation: List<String>.from(m['rotation'] as List),
      frequency: Frequency.values.byName(m['frequency'] as String),
      anchorDate: parseIsoDate(m['anchorDate'] as String),
      chores: maps('chores').map(Chore.fromMap).toList(),
      reminders: maps('reminders').map(ReminderRule.fromMap).toList(),
    );
  }

  // ---- Internals ----

  Household _copy({
    String? inviteCode,
    List<String>? memberUids,
    List<Member>? members,
    List<String>? rotation,
    Frequency? frequency,
    DateTime? anchorDate,
    List<Chore>? chores,
    List<ReminderRule>? reminders,
  }) => Household(
    id: id,
    name: name,
    inviteCode: inviteCode ?? this.inviteCode,
    memberUids: memberUids ?? this.memberUids,
    members: members ?? this.members,
    rotation: rotation ?? this.rotation,
    frequency: frequency ?? this.frequency,
    anchorDate: anchorDate ?? this.anchorDate,
    chores: chores ?? this.chores,
    reminders: reminders ?? this.reminders,
  );

  Household _mapChore(String choreId, Chore Function(Chore) change) =>
      _copy(chores: [for (final c in chores) c.id == choreId ? change(c) : c]);

  /// Re-anchors every chore on the current cycle. Required before [rotation]
  /// changes, otherwise the change would reshuffle current assignments.
  Household _rebased(DateTime today) {
    final cycle = cycleAt(today);
    return _copy(
      chores: [
        for (final c in chores)
          c.copyWith(anchorMemberId: assigneeId(c, cycle), anchorCycle: cycle),
      ],
    );
  }

  String _leastLoaded(Iterable<Chore> among, int cycle, List<String> ids) {
    final load = {for (final id in ids) id: 0};
    for (final c in among) {
      final id = assigneeId(c, cycle);
      if (load.containsKey(id)) load[id] = load[id]! + 1;
    }
    return ids.reduce((a, b) => load[b]! < load[a]! ? b : a);
  }

  /// Moves as few chores as possible so that nobody has two more than anyone
  /// else. Finished chores stay where they are.
  Household _balanced(DateTime today) {
    if (rotation.length < 2) return this;
    final cycle = cycleAt(today);
    var result = this;
    while (true) {
      final byMember = {for (final id in rotation) id: <Chore>[]};
      for (final c in result.chores) {
        byMember[result.assigneeId(c, cycle)]?.add(c);
      }
      int count(String id) => byMember[id]!.length;
      final most = rotation.reduce((a, b) => count(b) > count(a) ? b : a);
      final least = rotation.reduce((a, b) => count(b) < count(a) ? b : a);
      if (count(most) - count(least) < 2) return result;

      final open = byMember[most]!.where((c) => !result.isDone(c, today));
      if (open.isEmpty) return result;
      result = result.assignChore(open.last.id, least, today);
    }
  }
}
