import 'package:flutter/material.dart';

import '../models/household.dart';
import '../services/household_service.dart';
import '../services/reminder_service.dart';
import '../widgets/common.dart';

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Household-wide deadlines, plus this phone's on/off switch.
class RemindersTab extends StatefulWidget {
  const RemindersTab({
    super.key,
    required this.household,
    required this.service,
    required this.onChange,
    required this.onPhoneSettingChanged,
  });

  final Household household;
  final HouseholdService service;
  final Future<void> Function(Household Function(Household)) onChange;
  final VoidCallback onPhoneSettingChanged;

  @override
  State<RemindersTab> createState() => _RemindersTabState();
}

class _RemindersTabState extends State<RemindersTab> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    if (!ReminderService.instance.supported) return;
    ReminderService.instance.isEnabled().then((on) {
      if (mounted) setState(() => _enabled = on);
    });
  }

  Future<void> _toggle(bool on) async {
    if (on && !await ReminderService.instance.requestPermission()) {
      if (mounted) {
        showMessage(context, 'Allow notifications in your phone settings.');
      }
      return;
    }
    await ReminderService.instance.setEnabled(on);
    if (!mounted) return;
    setState(() => _enabled = on);
    widget.onPhoneSettingChanged();
  }

  String _describe(BuildContext context, ReminderRule r) {
    final time = TimeOfDay(hour: r.hour, minute: r.minute).format(context);
    final day = _weekdays[r.weekday - 1];
    return switch (widget.household.frequency) {
      Frequency.daily => 'Every day at $time',
      Frequency.weekly => '$day at $time',
      Frequency.biweekly => '$day of the second week at $time',
      Frequency.monthly => 'Day ${r.monthDay} of the month at $time',
    };
  }

  /// Picks a day (unless chores rotate daily) and then a time.
  Future<void> _edit([ReminderRule? existing]) async {
    final frequency = widget.household.frequency;
    final id = existing?.id ?? widget.service.newId();
    var weekday = existing?.weekday ?? DateTime.sunday;
    var monthDay = existing?.monthDay ?? 28;

    if (frequency != Frequency.daily) {
      final monthly = frequency == Frequency.monthly;
      final picked = await showDialog<int>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(monthly ? 'Which day of the month?' : 'Which day?'),
          children: [
            for (var i = 1; i <= (monthly ? 28 : 7); i++)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, i),
                child: Text(monthly ? 'Day $i' : _weekdays[i - 1]),
              ),
          ],
        ),
      );
      if (picked == null) return;
      if (monthly) {
        monthDay = picked;
      } else {
        weekday = picked;
      }
    }
    if (!mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: existing?.hour ?? 18,
        minute: existing?.minute ?? 0,
      ),
    );
    if (time == null || !mounted) return;

    final rule = ReminderRule(
      id: id,
      hour: time.hour,
      minute: time.minute,
      weekday: weekday,
      monthDay: monthDay,
    );
    await widget.onChange((h) => h.saveReminder(rule));
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;
    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Set when chores are due. Anyone whose chore is not ticked off by '
            'then gets a reminder. These apply to the whole household.',
          ),
        ),
        for (final r in widget.household.reminders)
          ListTile(
            key: ValueKey(r.id),
            leading: const Icon(Icons.alarm),
            title: Text(_describe(context, r)),
            onTap: () => _edit(r),
            trailing: IconButton(
              tooltip: 'Delete reminder',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => widget.onChange((h) => h.removeReminder(r.id)),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Add reminder'),
          onTap: _edit,
        ),
        const Divider(height: 32),
        if (!ReminderService.instance.supported)
          const ListTile(
            leading: Icon(Icons.phone_iphone),
            title: Text('Notifications only arrive in the phone app'),
          )
        else if (enabled != null)
          SwitchListTile(
            title: const Text('Notify me on this phone'),
            subtitle: const Text(
              'Each person turns this on for their own phone. Open the app '
              'now and then to pick up changes.',
            ),
            value: enabled,
            onChanged: _toggle,
          ),
      ],
    );
  }
}
