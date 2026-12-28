/// Works out which reminders one person should get. Plain Dart, unit tested.
library;

import 'household.dart';

class Reminder {
  const Reminder(this.when, this.title, this.body);

  /// Local time.
  final DateTime when;
  final String title;
  final String body;
}

/// iOS keeps at most 64 pending notifications per app.
const maxReminders = 40;

/// For each household deadline coming up, a reminder for [memberId] listing
/// their chores that are not ticked off. Ticking one off re-plans, which drops
/// it from the pending reminders.
List<Reminder> planReminders(
  Household household,
  String memberId,
  DateTime now,
) {
  final today = dateOnly(now);
  final current = household.cycleAt(today);
  final cyclesAhead = household.frequency == Frequency.daily ? 30 : 8;
  final result = <Reminder>[];

  for (var cycle = current; cycle < current + cyclesAhead; cycle++) {
    final open = household.chores
        .where((c) => household.assigneeId(c, cycle) == memberId)
        .where((c) => cycle != current || !household.isDone(c, today))
        .map((c) => c.title)
        .toList();
    if (open.isEmpty) continue;

    for (final rule in household.reminders) {
      final day = household.deadline(rule, cycle);
      final when = DateTime(
        day.year,
        day.month,
        day.day,
        rule.hour,
        rule.minute,
      );
      if (when.isAfter(now)) {
        result.add(Reminder(when, 'Still to do', open.join(', ')));
      }
    }
  }
  result.sort((a, b) => a.when.compareTo(b.when));
  return result.take(maxReminders).toList();
}
