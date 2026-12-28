import 'package:flutter/material.dart';

import '../models/household.dart';
import '../widgets/common.dart';

/// Who is doing what in this cycle, with the signed-in user's chores first.
class ChoresTab extends StatelessWidget {
  const ChoresTab({
    super.key,
    required this.household,
    required this.uid,
    required this.today,
    required this.onChange,
  });

  final Household household;
  final String uid;
  final DateTime today;
  final Future<void> Function(Household Function(Household)) onChange;

  @override
  Widget build(BuildContext context) {
    final h = household;
    if (h.chores.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'No chores yet. Add one and it will rotate between everyone.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final cycle = h.cycleAt(today);
    final nextStart = h.cycleStart(cycle + 1);
    final myId = h.memberForUid(uid)?.id;

    final people = [
      ...h.members.where((m) => m.id == myId),
      ...h.members.where((m) => m.id != myId),
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        ListTile(
          leading: const Icon(Icons.autorenew),
          title: Text(h.frequency.label),
          subtitle: Text(
            'Next rotation: '
            '${MaterialLocalizations.of(context).formatMediumDate(DateTime(nextStart.year, nextStart.month, nextStart.day))}',
          ),
        ),
        for (final person in people)
          if (h.chores.any((c) => h.assigneeId(c, cycle) == person.id)) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                person.id == myId
                    ? 'Your chores ${h.frequency.currentPhrase}'
                    : person.name,
                style: theme.textTheme.titleMedium,
              ),
            ),
            for (final chore in h.chores.where(
              (c) => h.assigneeId(c, cycle) == person.id,
            ))
              _tile(context, chore, cycle),
          ],
      ],
    );
  }

  Widget _tile(BuildContext context, Chore chore, int cycle) {
    final h = household;
    final done = h.isDone(chore, today);
    final next = h.memberById(h.assigneeId(chore, cycle + 1))?.name ?? '';
    return CheckboxListTile(
      key: ValueKey(chore.id),
      controlAffinity: ListTileControlAffinity.leading,
      value: done,
      onChanged: (v) =>
          onChange((h) => h.setDone(chore.id, v ?? false, DateTime.now())),
      title: Text(
        chore.title,
        style: done
            ? const TextStyle(decoration: TextDecoration.lineThrough)
            : null,
      ),
      subtitle: Text('Next: $next'),
      secondary: PopupMenuButton<String>(
        tooltip: 'Options for ${chore.title}',
        onSelected: (action) => _onAction(context, action, chore),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'rename', child: Text('Rename')),
          PopupMenuItem(value: 'assign', child: Text('Give to someone else')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    );
  }

  Future<void> _onAction(
    BuildContext context,
    String action,
    Chore chore,
  ) async {
    switch (action) {
      case 'rename':
        final title = await askForText(
          context,
          title: 'Rename chore',
          label: 'Chore',
          initial: chore.title,
        );
        if (title != null) {
          await onChange((h) => h.renameChore(chore.id, title));
        }
      case 'assign':
        final memberId = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text('Who takes "${chore.title}"?'),
            children: [
              for (final m in household.members)
                if (household.rotation.contains(m.id))
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, m.id),
                    child: Text(m.name),
                  ),
            ],
          ),
        );
        if (memberId != null) {
          await onChange(
            (h) => h.assignChore(chore.id, memberId, DateTime.now()),
          );
        }
      case 'delete':
        final ok = await confirm(
          context,
          title: 'Delete "${chore.title}"?',
          message: 'It is removed for the whole household.',
          action: 'Delete',
        );
        if (ok) {
          await onChange((h) => h.removeChore(chore.id, DateTime.now()));
        }
    }
  }
}
