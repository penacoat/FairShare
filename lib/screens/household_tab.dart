import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/household.dart';
import '../services/household_service.dart';
import '../services/reminder_service.dart';
import '../widgets/common.dart';

/// Members, invite code, rotation schedule and account actions.
class HouseholdTab extends StatefulWidget {
  const HouseholdTab({
    super.key,
    required this.household,
    required this.uid,
    required this.service,
    required this.onChange,
  });

  final Household household;
  final String uid;
  final HouseholdService service;
  final Future<void> Function(Household Function(Household)) onChange;

  @override
  State<HouseholdTab> createState() => _HouseholdTabState();
}

class _HouseholdTabState extends State<HouseholdTab> {
  Future<void> _addPerson() async {
    final name = await askForText(
      context,
      title: 'Add someone without the app',
      label: 'Name',
      maxLength: 30,
    );
    if (name == null || !mounted) return;
    final id = widget.service.newId();
    await widget.onChange((h) => h.addMember(id, name, DateTime.now()));
  }

  Future<void> _remove(Member member, {required bool self}) async {
    final ok = await confirm(
      context,
      title: self ? 'Leave household?' : 'Remove ${member.name}?',
      message: self
          ? 'Your chores are shared among the others. If nobody else has an '
                'account here, the household is deleted.'
          : 'Their chores are shared among everyone else.',
      action: self ? 'Leave' : 'Remove',
    );
    if (!ok || !mounted) return;
    await guard(
      context,
      () => widget.service.removeMember(
        widget.household.id,
        member.id,
        byUid: widget.uid,
      ),
    );
  }

  Future<void> _signOut() async {
    await ReminderService.instance.cancelAll();
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.household;
    final me = h.memberForUid(widget.uid);
    final titles = Theme.of(context).textTheme.titleMedium;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(text, style: titles),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        heading('Members'),
        for (final m in h.members)
          ListTile(
            leading: CircleAvatar(
              child: Text(m.name.characters.first.toUpperCase()),
            ),
            title: Text(m.id == me?.id ? '${m.name} (you)' : m.name),
            subtitle: m.uid == null ? const Text('No account') : null,
            trailing: m.id == me?.id
                ? null
                : IconButton(
                    tooltip: 'Remove ${m.name}',
                    icon: const Icon(Icons.person_remove_outlined),
                    onPressed: () => _remove(m, self: false),
                  ),
          ),
        ListTile(
          leading: const Icon(Icons.person_add_outlined),
          title: const Text('Add someone without the app'),
          onTap: _addPerson,
        ),
        ListTile(
          leading: const Icon(Icons.key_outlined),
          title: Text('Invite code: ${h.inviteCode}'),
          subtitle: const Text('Housemates enter this to join. Tap to copy.'),
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: h.inviteCode));
            if (context.mounted) showMessage(context, 'Invite code copied.');
          },
        ),

        heading('Rotation schedule'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DropdownButtonFormField<Frequency>(
            key: ValueKey(h.frequency),
            initialValue: h.frequency,
            decoration: const InputDecoration(labelText: 'Chores rotate'),
            items: [
              for (final f in Frequency.values)
                DropdownMenuItem(value: f, child: Text(f.label)),
            ],
            onChanged: (f) {
              if (f == null || f == h.frequency) return;
              final day = h.frequency.usesWeekday
                  ? h.anchorDate.weekday
                  : DateTime.monday;
              widget.onChange(
                (h) => h.setSchedule(f, DateTime.now(), weekday: day),
              );
            },
          ),
        ),
        if (h.frequency.usesWeekday) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<int>(
              key: ValueKey(h.anchorDate),
              initialValue: h.anchorDate.weekday,
              decoration: const InputDecoration(labelText: 'Changes over on'),
              items: [
                for (final (i, day) in const [
                  'Monday',
                  'Tuesday',
                  'Wednesday',
                  'Thursday',
                  'Friday',
                  'Saturday',
                  'Sunday',
                ].indexed)
                  DropdownMenuItem(value: i + 1, child: Text(day)),
              ],
              onChanged: (day) {
                if (day == null || day == h.anchorDate.weekday) return;
                widget.onChange(
                  (h) =>
                      h.setSchedule(h.frequency, DateTime.now(), weekday: day),
                );
              },
            ),
          ),
        ],

        const Divider(height: 32),
        if (me != null)
          ListTile(
            leading: const Icon(Icons.exit_to_app),
            title: const Text('Leave household'),
            onTap: () => _remove(me, self: true),
          ),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Sign out'),
          onTap: _signOut,
        ),
      ],
    );
  }
}
