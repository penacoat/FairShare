import 'dart:async';

import 'package:flutter/material.dart';

import '../models/household.dart';
import '../services/household_service.dart';
import '../services/reminder_service.dart';
import '../widgets/common.dart';
import 'chores_tab.dart';
import 'household_tab.dart';
import 'reminders_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.household,
    required this.uid,
    required this.service,
  });

  final Household household;
  final String uid;
  final HouseholdService service;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tab = 0;
  DateTime _today = dateOnly(DateTime.now());
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Moves chores on if the app is left open past midnight.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) => _refreshDate());
    _syncReminders();
    _finishJoining();
  }

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (old.household != widget.household) _syncReminders();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDate();
      _syncReminders();
    }
  }

  @override
  void dispose() {
    _clock.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _refreshDate() {
    final now = dateOnly(DateTime.now());
    if (now != _today) setState(() => _today = now);
  }

  void _syncReminders() =>
      ReminderService.instance.sync(widget.household, widget.uid);

  /// Repairs a join that was interrupted after its first write.
  Future<void> _finishJoining() async {
    final h = widget.household;
    final me = h.memberForUid(widget.uid);
    if (me == null || h.rotation.contains(me.id)) return;
    try {
      await widget.service.admit(h.id, widget.uid);
    } catch (_) {
      // Retried the next time the app opens.
    }
  }

  Future<void> _change(Household Function(Household) change) =>
      guard(context, () => widget.service.update(widget.household.id, change));

  Future<void> _addChore() async {
    final title = await askForText(context, title: 'New chore', label: 'Chore');
    if (title == null || !mounted) return;
    final id = widget.service.newId();
    await _change((h) => h.addChore(id, title, DateTime.now()));
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.household;
    return Scaffold(
      appBar: AppBar(title: Text(h.name)),
      body: switch (_tab) {
        0 => ChoresTab(
          household: h,
          uid: widget.uid,
          today: _today,
          onChange: _change,
        ),
        1 => RemindersTab(
          household: h,
          service: widget.service,
          onChange: _change,
          onPhoneSettingChanged: _syncReminders,
        ),
        _ => HouseholdTab(
          household: h,
          uid: widget.uid,
          service: widget.service,
          onChange: _change,
        ),
      },
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: _addChore,
              icon: const Icon(Icons.add),
              label: const Text('Add chore'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.checklist),
            label: 'Chores',
          ),
          const NavigationDestination(
            icon: Icon(Icons.alarm),
            label: 'Reminders',
          ),
          const NavigationDestination(
            icon: Icon(Icons.group_outlined),
            label: 'Household',
          ),
        ],
      ),
    );
  }
}
