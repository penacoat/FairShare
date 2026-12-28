import 'package:fair_share/models/household.dart';
import 'package:fair_share/models/reminder_plan.dart';
import 'package:flutter_test/flutter_test.dart';

// A Wednesday.
final today = DateTime(2026, 12, 23);

Household house({int people = 3, int chores = 3}) {
  var h = Household.create(
    id: 'h',
    name: 'Flat',
    inviteCode: 'ABCDEFGH',
    uid: 'u0',
    memberName: 'Ann',
    today: today,
  );
  for (var i = 1; i < people; i++) {
    h = h.addMember('m$i', 'P$i', today);
  }
  for (var i = 0; i < chores; i++) {
    h = h.addChore('c$i', 'Chore $i', today);
  }
  return h;
}

List<String> who(Household h, [DateTime? date]) => [
  for (final c in h.chores) h.assigneeId(c, h.cycleAt(date ?? today)),
];

/// Chores per member in the given cycle.
List<int> loads(Household h, int cycle) => [
  for (final id in h.rotation)
    h.chores.where((c) => h.assigneeId(c, cycle) == id).length,
];

bool fair(Household h) {
  for (var k = 0; k < 12; k++) {
    final l = loads(h, h.cycleAt(today) + k)..sort();
    if (l.last - l.first > 1) return false;
  }
  return true;
}

void main() {
  group('rotation', () {
    test('new chores are spread out and move on each week', () {
      final h = house();
      expect(who(h), ['u0', 'm1', 'm2']);
      expect(who(h, DateTime(2026, 12, 27)), ['u0', 'm1', 'm2']); // Sunday
      expect(who(h, DateTime(2026, 12, 28)), ['m1', 'm2', 'u0']); // Monday
      expect(who(h, DateTime(2027, 1, 11)), ['u0', 'm1', 'm2']);
    });

    test('dates before the anchor still resolve', () {
      expect(who(house(), DateTime(2026, 12, 14)), ['m2', 'u0', 'm1']);
    });

    test('monthly cycles follow calendar months', () {
      final h = house().setSchedule(Frequency.monthly, today);
      expect(h.cycleAt(DateTime(2026, 12, 31)), 0);
      expect(h.cycleAt(DateTime(2027, 1, 1)), 1);
      expect(isoDate(h.cycleStart(13)), '2028-01-01');
    });

    test('changing the schedule keeps assignments and ticks', () {
      var h = house().setDone('c0', true, today);
      for (final f in Frequency.values) {
        final next = h.setSchedule(f, today, weekday: DateTime.friday);
        expect(who(next), who(h), reason: f.name);
        expect(next.isDone(next.chores.first, today), isTrue, reason: f.name);
      }
    });

    test('a tick only lasts for its own cycle', () {
      final h = house().setDone('c0', true, today);
      expect(h.isDone(h.chores.first, today), isTrue);
      expect(h.isDone(h.chores.first, DateTime(2026, 12, 28)), isFalse);
    });
  });

  group('members', () {
    test('a newcomer gets a fair share straight away and later', () {
      final h = house(people: 2, chores: 6).addMember('new', 'Zed', today);
      expect(loads(h, h.cycleAt(today)), [2, 2, 2]);
      expect(fair(h), isTrue);
    });

    test('removing someone shares out their chores', () {
      final before = house(people: 4, chores: 8);
      final h = before.removeMember('m1', today);
      expect(h.rotation, ['u0', 'm2', 'm3']);
      expect(who(h), isNot(contains('m1')));
      expect(fair(h), isTrue);
    });

    test('removing someone in a later cycle still works', () {
      final later = DateTime(2027, 2, 3);
      final h = house(people: 4, chores: 4).removeMember('m2', later);
      expect(who(h, later).toSet(), {'u0', 'm1', 'm3'});
    });

    test('joining replaces a placeholder with the same name', () {
      var h = house(people: 2, chores: 2);
      final map = h.toMap();
      map['memberUids'] = ['u0', 'u9'];
      map['members'] = [
        ...map['members'] as List,
        const Member(id: 'u9', name: ' p1 ', uid: 'u9').toMap(),
      ];
      h = Household.fromMap('h', map).admit('u9', today);
      expect(h.rotation, ['u0', 'u9']);
      expect(h.memberById('m1'), isNull);
      expect(who(h), ['u0', 'u9']);
      expect(h.admit('u9', today).rotation, ['u0', 'u9']);
    });

    test('the last account leaving empties memberUids', () {
      expect(house().removeMember('u0', today).memberUids, isEmpty);
    });
  });

  test('survives a round trip through a map', () {
    final h = house()
        .setDone('c1', true, today)
        .saveReminder(const ReminderRule(id: 'r', hour: 18, minute: 0));
    expect(Household.fromMap('h', h.toMap()).toMap(), h.toMap());
  });

  group('reminders', () {
    final now = DateTime(2026, 12, 23, 9);
    const friday = ReminderRule(
      id: 'r',
      hour: 18,
      minute: 0,
      weekday: DateTime.friday,
    );

    test('fires at the household deadline each week', () {
      final plan = planReminders(house().saveReminder(friday), 'u0', now);
      expect(plan.first.when, DateTime(2026, 12, 25, 18));
      expect(plan.first.body, 'Chore 0');
      expect(plan[1].when, DateTime(2027, 1, 1, 18));
      expect(plan[1].body, 'Chore 2');
    });

    test('nothing this week once the chore is ticked off', () {
      final h = house().saveReminder(friday).setDone('c0', true, today);
      expect(planReminders(h, 'u0', now).first.when, DateTime(2027, 1, 1, 18));
    });

    test('no reminders until the household adds one', () {
      expect(planReminders(house(), 'u0', now), isEmpty);
    });

    test('saving an existing reminder replaces it, and it can be deleted', () {
      var h = house().saveReminder(friday);
      h = h.saveReminder(const ReminderRule(id: 'r', hour: 9, minute: 30));
      expect(h.reminders.single.hour, 9);
      expect(h.removeReminder('r').reminders, isEmpty);
    });

    test('lands inside the cycle on every schedule', () {
      for (final f in Frequency.values) {
        final h = house().setSchedule(f, today, weekday: DateTime.thursday);
        for (var k = 0; k < 14; k++) {
          final day = h.deadline(friday, k);
          expect(h.cycleAt(day), k, reason: f.name);
        }
      }
    });

    test('stays within the notification limit', () {
      var h = house(people: 1).setSchedule(Frequency.daily, today);
      for (var i = 0; i < 3; i++) {
        h = h.saveReminder(ReminderRule(id: '$i', hour: 10 + i, minute: 0));
      }
      expect(planReminders(h, 'u0', now).length, maxReminders);
    });
  });
}
