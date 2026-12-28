import 'package:flutter/material.dart';

import '../services/household_service.dart';
import '../services/reminder_service.dart';
import '../widgets/common.dart';
import 'home_screen.dart';
import 'setup_screen.dart';

/// Shows setup or the home screen depending on whether the user is in a
/// household, and reacts live if they are removed from one.
class HouseholdGate extends StatefulWidget {
  const HouseholdGate({super.key, required this.uid, required this.service});

  final String uid;
  final HouseholdService service;

  @override
  State<HouseholdGate> createState() => _HouseholdGateState();
}

class _HouseholdGateState extends State<HouseholdGate> {
  late final Stream<HouseholdState> _stream = widget.service.watch(widget.uid);

  @override
  Widget build(BuildContext context) => StreamBuilder<HouseholdState>(
    stream: _stream,
    builder: (context, snap) {
      if (snap.hasError) {
        return const Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Could not load your household. Check your connection and '
                'that the Firestore rules have been deployed.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
      }
      final state = snap.data;
      if (state == null || state.loading) {
        return const LoadingScreen(message: 'Connecting…');
      }
      final household = state.household;
      if (household == null) {
        ReminderService.instance.cancelAll();
        return SetupScreen(uid: widget.uid, service: widget.service);
      }
      return HomeScreen(
        household: household,
        uid: widget.uid,
        service: widget.service,
      );
    },
  );
}
